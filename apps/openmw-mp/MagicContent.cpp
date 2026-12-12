#include "MagicContent.hpp"

#include <components/esm/defs.hpp>
#include <components/esm/attr.hpp>
#include <components/esm3/loadclas.hpp>
#include <components/esm3/loadcell.hpp>
#include <components/esm3/cellref.hpp>
#include <components/esm3/loadcrea.hpp>
#include <components/esm3/loadench.hpp>
#include <components/esm3/loadgmst.hpp>
#include <components/esm3/loadingr.hpp>
#include <components/esm3/loadmgef.hpp>
#include <components/esm3/loadnpc.hpp>
#include <components/esm3/loadrace.hpp>
#include <components/esm3/loadbsgn.hpp>
#include <components/esm3/loadskil.hpp>
#include <components/esm3/loadspel.hpp>
#include <components/esm3/loadalch.hpp>
#include <components/esm3/readerscache.hpp>
#include <components/esmloader/esmdata.hpp>
#include <components/esmloader/lessbyid.hpp>
#include <components/esmloader/load.hpp>
#include <components/files/collections.hpp>
#include <components/misc/strings/lower.hpp>
#include <components/toutf8/toutf8.hpp>

#include <algorithm>
#include <cmath>
#include <map>
#include <stdexcept>
#include <string_view>

namespace mwmp
{
    namespace
    {
        template <class T>
        const T* findRecord(const std::vector<T>& records,
            const ESM::RefId& id)
        {
            const auto it = std::lower_bound(
                records.begin(), records.end(), id, EsmLoader::LessById{});
            return it == records.end() || it->mId != id ? nullptr : &*it;
        }

        std::string canonicalId(const ESM::RefId& id)
        {
            if (id.empty())
                return {};
            return Misc::StringUtils::lowerCase(id.getRefIdString());
        }

        mechanics::SpellRange spellRange(int range)
        {
            switch (range)
            {
                case ESM::RT_Self: return mechanics::SpellRange::Self;
                case ESM::RT_Touch: return mechanics::SpellRange::Touch;
                case ESM::RT_Target: return mechanics::SpellRange::Target;
                default: throw std::runtime_error("magic effect has an invalid range");
            }
        }

        double rangeLimit(mechanics::SpellRange range,
            const MagicContentOptions& options)
        {
            switch (range)
            {
                case mechanics::SpellRange::Self: return 0;
                case mechanics::SpellRange::Touch: return options.maximumTouchRange;
                case mechanics::SpellRange::Target: return options.maximumTargetRange;
            }
            return 0;
        }

        double effectCost(const ESM::ENAMstruct& effect,
            const ESM::MagicEffect& magicEffect, double effectCostMultiplier)
        {
            const bool hasMagnitude
                = (magicEffect.mData.mFlags & ESM::MagicEffect::NoMagnitude) == 0;
            const bool hasDuration
                = (magicEffect.mData.mFlags & ESM::MagicEffect::NoDuration) == 0;
            const bool appliedOnce
                = (magicEffect.mData.mFlags & ESM::MagicEffect::AppliedOnce) != 0;
            const int minimumMagnitude
                = hasMagnitude ? std::max(1, effect.mMagnMin) : 1;
            const int maximumMagnitude
                = hasMagnitude ? std::max(1, effect.mMagnMax) : 1;
            int duration = hasDuration ? effect.mDuration : 1;
            if (!appliedOnce)
                duration = std::max(1, duration);

            double result = 0.5 * (minimumMagnitude + maximumMagnitude);
            result *= 0.1 * magicEffect.mData.mBaseCost;
            result *= duration;
            result += 0.05 * std::max(0, effect.mArea)
                * magicEffect.mData.mBaseCost;
            result *= effectCostMultiplier;
            if (effect.mRange == ESM::RT_Target)
                result *= 1.5;
            return std::max(0.0, result);
        }

        double castingDifficulty(const ESM::ENAMstruct& effect,
            const ESM::MagicEffect& magicEffect, double effectCostMultiplier)
        {
            double result = effect.mDuration;
            if ((magicEffect.mData.mFlags & ESM::MagicEffect::AppliedOnce) == 0)
                result = std::max(1.0, result);
            result *= 0.1 * magicEffect.mData.mBaseCost;
            result *= 0.5 * (effect.mMagnMin + effect.mMagnMax);
            result += effect.mArea * 0.05 * magicEffect.mData.mBaseCost;
            if (effect.mRange == ESM::RT_Target)
                result *= 1.5;
            return std::max(0.0, result * effectCostMultiplier);
        }

        double valueOrZero(const std::map<ESM::RefId, double>& values,
            const ESM::RefId& id)
        {
            const auto found = values.find(id);
            return found == values.end() ? 0.0 : found->second;
        }

        double roundEven(double value)
        {
            const double floorValue = std::floor(value);
            const double fraction = value - floorValue;
            if (fraction < 0.5)
                return floorValue;
            if (fraction > 0.5)
                return floorValue + 1;
            return std::fmod(floorValue, 2.0) == 0
                ? floorValue : floorValue + 1;
        }

        void addSpells(const ESM::SpellList& source,
            mechanics::ActorMagicTemplate& actor)
        {
            for (const ESM::RefId& id : source.mList)
            {
                const std::string value = canonicalId(id);
                if (!value.empty())
                    actor.spells.emplace(value);
            }
        }

        void addInventory(const ESM::InventoryList& source,
            mechanics::ActorMagicTemplate& actor)
        {
            for (const ESM::ContItem& item : source.mList)
            {
                const std::string id = canonicalId(item.mItem);
                if (id.empty() || item.mCount == 0)
                    continue;
                // Negative content counts mark restocking stock, not an empty
                // inventory. Seed the available quantity without signed overflow.
                const std::int64_t count = item.mCount;
                actor.inventory.push_back({ id, {}, -1, -1, count < 0 ? -count : count });
            }
        }

        std::map<ESM::RefId, double> autoNpcAttributes(const ESM::NPC& npc,
            const ESM::Race& race, const ESM::Class& characterClass,
            const std::vector<ESM::Skill>& skills)
        {
            std::map<ESM::RefId, double> result;
            const bool male = (npc.mFlags & ESM::NPC::Female) == 0;
            for (int index = 0; index < ESM::Attribute::Length; ++index)
            {
                const ESM::RefId id = ESM::Attribute::indexToRefId(index);
                result.emplace(id, race.mData.getAttribute(id, male));
            }
            for (const ESM::RefId& id : characterClass.mData.mAttribute)
            {
                if (!id.empty())
                    result[id] += 10;
            }
            for (auto& [attribute, value] : result)
            {
                double multiplier = 0;
                for (const ESM::Skill& skill : skills)
                {
                    if (skill.mData.mAttribute != attribute)
                        continue;
                    double addition = 0.2;
                    for (std::size_t i = 0; i < characterClass.mData.mMinorSkills.size(); ++i)
                    {
                        if (characterClass.mData.mMinorSkills[i] == skill.mId)
                            addition = 0.5;
                        if (characterClass.mData.mMajorSkills[i] == skill.mId)
                            addition = 1.0;
                    }
                    multiplier += addition;
                }
                value = std::min(100.0, roundEven(value
                    + (static_cast<double>(npc.mNpdt.mLevel) - 1.0)
                        * multiplier));
            }
            return result;
        }

        std::map<ESM::RefId, double> autoNpcSkills(const ESM::NPC& npc,
            const ESM::Race& race, const ESM::Class& characterClass,
            const std::vector<ESM::Skill>& skills)
        {
            std::map<ESM::RefId, double> result;
            for (const ESM::Skill& skill : skills)
            {
                double value = 0;
                for (const auto& minorSkill : characterClass.mData.mMinorSkills)
                {
                    if (minorSkill == skill.mId)
                        value += 10;
                }
                for (const auto& majorSkill : characterClass.mData.mMajorSkills)
                {
                    if (majorSkill == skill.mId)
                        value += 25;
                }
                const auto raceBonus = std::find_if(race.mData.mBonus.begin(),
                    race.mData.mBonus.end(), [&skill](const auto& bonus) {
                        return bonus.mSkill == skill.mId;
                    });
                if (raceBonus != race.mData.mBonus.end())
                    value += raceBonus->mBonus;
                value += 5;

                double majorityMultiplier = 0.1;
                if (std::find(characterClass.mData.mMinorSkills.begin(),
                        characterClass.mData.mMinorSkills.end(), skill.mId)
                        != characterClass.mData.mMinorSkills.end()
                    || std::find(characterClass.mData.mMajorSkills.begin(),
                           characterClass.mData.mMajorSkills.end(), skill.mId)
                        != characterClass.mData.mMajorSkills.end())
                {
                    majorityMultiplier = 1.0;
                }
                double specializationMultiplier = 0;
                if (skill.mData.mSpecialization
                    == characterClass.mData.mSpecialization)
                {
                    specializationMultiplier = 0.5;
                    value += 5;
                }
                value += (static_cast<double>(npc.mNpdt.mLevel) - 1.0)
                    * (majorityMultiplier + specializationMultiplier);
                result.emplace(skill.mId,
                    std::min(100.0, roundEven(value)));
            }
            return result;
        }

        void addMagicSkills(const std::map<ESM::RefId, double>& skills,
            mechanics::ActorMagicTemplate& actor)
        {
            for (int index = 0; index < ESM::MagicSchool::Length; ++index)
            {
                const ESM::RefId id = ESM::MagicSchool::indexToSkillRefId(index);
                actor.magicSkills.emplace(canonicalId(id), valueOrZero(skills, id));
            }
            actor.enchantSkill = valueOrZero(skills, ESM::Skill::Enchant);
        }

        std::vector<mechanics::ActorMagicTemplate> makeActorTemplates(
            const EsmLoader::EsmData& data, double npcMagickaMultiplier)
        {
            std::vector<mechanics::ActorMagicTemplate> result;
            result.reserve(data.mNpcs.size() + data.mCreatures.size());
            for (const ESM::NPC& npc : data.mNpcs)
            {
                mechanics::ActorMagicTemplate actor;
                actor.refId = canonicalId(npc.mId);
                std::map<ESM::RefId, double> attributes;
                std::map<ESM::RefId, double> skills;
                const ESM::Race* race = findRecord(data.mRaces, npc.mRace);
                if (npc.mNpdtType == ESM::NPC::NPC_WITH_AUTOCALCULATED_STATS)
                {
                    const ESM::Class* characterClass
                        = findRecord(data.mClasses, npc.mClass);
                    if (race == nullptr || characterClass == nullptr)
                        continue;
                    attributes = autoNpcAttributes(
                        npc, *race, *characterClass, data.mSkills);
                    skills = autoNpcSkills(npc, *race, *characterClass, data.mSkills);
                    const double strength = valueOrZero(
                        attributes, ESM::Attribute::Strength);
                    const double endurance = valueOrZero(
                        attributes, ESM::Attribute::Endurance);
                    int healthMultiplier = 3;
                    if (characterClass->mData.mSpecialization == ESM::Class::Combat)
                        healthMultiplier += 2;
                    else if (characterClass->mData.mSpecialization == ESM::Class::Stealth)
                        healthMultiplier += 1;
                    if (std::find(characterClass->mData.mAttribute.begin(),
                            characterClass->mData.mAttribute.end(),
                            ESM::Attribute::Endurance)
                        != characterClass->mData.mAttribute.end())
                    {
                        ++healthMultiplier;
                    }
                    actor.maximumHealth = std::floor(0.5 * (strength + endurance))
                        + healthMultiplier * (npc.mNpdt.mLevel - 1);
                    actor.maximumMagicka = npcMagickaMultiplier
                        * valueOrZero(attributes, ESM::Attribute::Intelligence);
                    actor.maximumFatigue = strength + endurance
                        + valueOrZero(attributes, ESM::Attribute::Agility)
                        + valueOrZero(attributes, ESM::Attribute::Willpower);
                }
                else
                {
                    for (const auto& [id, value] : npc.mNpdt.mAttributes)
                        attributes.emplace(id, value);
                    for (const auto& [id, value] : npc.mNpdt.mSkills)
                        skills.emplace(id, value);
                    actor.maximumHealth = npc.mNpdt.mHealth;
                    actor.maximumMagicka = npc.mNpdt.mMana;
                    actor.maximumFatigue = npc.mNpdt.mFatigue;
                }
                actor.isNpc = true;
                actor.handToHand = valueOrZero(skills, ESM::Skill::HandToHand);
                actor.endurance = valueOrZero(attributes, ESM::Attribute::Endurance);
                actor.willpower = valueOrZero(
                    attributes, ESM::Attribute::Willpower);
                actor.luck = valueOrZero(attributes, ESM::Attribute::Luck);
                addMagicSkills(skills, actor);
                addSpells(npc.mSpells, actor);
                if (race != nullptr)
                    addSpells(race->mPowers, actor);
                addInventory(npc.mInventory, actor);
                result.push_back(std::move(actor));
            }

            for (const ESM::Creature& creature : data.mCreatures)
            {
                mechanics::ActorMagicTemplate actor;
                actor.refId = canonicalId(creature.mId);
                actor.maximumHealth = std::max(0, creature.mData.mHealth);
                actor.maximumMagicka = std::max(0, creature.mData.mMana);
                actor.maximumFatigue = std::max(0, creature.mData.mFatigue);
                actor.willpower = std::max(0,
                    creature.mData.getAttribute(ESM::Attribute::Willpower));
                actor.luck = std::max(0,
                    creature.mData.getAttribute(ESM::Attribute::Luck));
                actor.endurance = std::max(0, creature.mData.getAttribute(ESM::Attribute::Endurance));
                actor.enchantSkill = std::max(0, creature.mData.mMagic);
                for (int index = 0; index < ESM::MagicSchool::Length; ++index)
                {
                    actor.magicSkills.emplace(canonicalId(
                        ESM::MagicSchool::indexToSkillRefId(index)),
                        std::max(0, creature.mData.mMagic));
                }
                addSpells(creature.mSpells, actor);
                addInventory(creature.mInventory, actor);
                result.push_back(std::move(actor));
            }
            return result;
        }

        mechanics::SpellEffectDefinition makeEffect(
            const ESM::ENAMstruct& effect, const ESM::MagicEffect& magicEffect,
            double effectCostMultiplier, const MagicContentOptions& options)
        {
            const bool hasMagnitude
                = (magicEffect.mData.mFlags & ESM::MagicEffect::NoMagnitude) == 0;
            const bool hasDuration
                = (magicEffect.mData.mFlags & ESM::MagicEffect::NoDuration) == 0;
            const mechanics::SpellRange range = spellRange(effect.mRange);

            mechanics::SpellEffectKind kind = mechanics::SpellEffectKind::Timed;
            // AppliedOnce controls how a modifier is applied, not its lifetime.
            // Weakness, shields and other modifiers still last for their duration.
            if (!hasDuration)
                kind = mechanics::SpellEffectKind::Instant;
            if (kind == mechanics::SpellEffectKind::Instant)
            {
                if (magicEffect.mId == ESM::MagicEffect::DamageHealth
                    || magicEffect.mId == ESM::MagicEffect::FireDamage
                    || magicEffect.mId == ESM::MagicEffect::FrostDamage
                    || magicEffect.mId == ESM::MagicEffect::ShockDamage
                    || magicEffect.mId == ESM::MagicEffect::Poison
                    || magicEffect.mId == ESM::MagicEffect::SunDamage)
                    kind = mechanics::SpellEffectKind::DamageHealth;
                else if (magicEffect.mId == ESM::MagicEffect::RestoreHealth)
                    kind = mechanics::SpellEffectKind::RestoreHealth;
                else if (magicEffect.mId == ESM::MagicEffect::DamageMagicka)
                    kind = mechanics::SpellEffectKind::DamageMagicka;
                else if (magicEffect.mId == ESM::MagicEffect::RestoreMagicka)
                    kind = mechanics::SpellEffectKind::RestoreMagicka;
                else if (magicEffect.mId == ESM::MagicEffect::DamageFatigue)
                    kind = mechanics::SpellEffectKind::DamageFatigue;
                else if (magicEffect.mId == ESM::MagicEffect::RestoreFatigue)
                    kind = mechanics::SpellEffectKind::RestoreFatigue;
                else if (magicEffect.mId == ESM::MagicEffect::AbsorbHealth)
                    kind = mechanics::SpellEffectKind::AbsorbHealth;
                else if (magicEffect.mId == ESM::MagicEffect::AbsorbMagicka)
                    kind = mechanics::SpellEffectKind::AbsorbMagicka;
                else if (magicEffect.mId == ESM::MagicEffect::AbsorbFatigue)
                    kind = mechanics::SpellEffectKind::AbsorbFatigue;
            }

            std::string argument;
            if (!effect.mAttribute.empty())
                argument = canonicalId(effect.mAttribute);
            else if (!effect.mSkill.empty())
                argument = canonicalId(effect.mSkill);

            return mechanics::SpellEffectDefinition(
                canonicalId(magicEffect.mId), std::move(argument), kind, range,
                hasMagnitude ? effect.mMagnMin : 1,
                hasMagnitude ? effect.mMagnMax : 1,
                kind == mechanics::SpellEffectKind::Timed
                    ? std::max(1, effect.mDuration) : 0,
                rangeLimit(range, options), canonicalId(magicEffect.mData.mSchool),
                castingDifficulty(effect, magicEffect, effectCostMultiplier));
        }

        template <class Record>
        std::vector<mechanics::SpellEffectDefinition> makeEffects(
            const Record& record, const EsmLoader::EsmData& data,
            double effectCostMultiplier, const MagicContentOptions& options)
        {
            std::vector<mechanics::SpellEffectDefinition> result;
            result.reserve(record.mEffects.mList.size());
            for (const ESM::IndexedENAMstruct& effect : record.mEffects.mList)
            {
                const ESM::MagicEffect* magicEffect
                    = findRecord(data.mMagicEffects, effect.mData.mEffectID);
                if (magicEffect == nullptr)
                    throw std::runtime_error("magic content references an unknown effect");
                result.push_back(makeEffect(
                    effect.mData, *magicEffect, effectCostMultiplier, options));
            }
            return result;
        }

        template <class Record>
        double automaticCost(const Record& record,
            const EsmLoader::EsmData& data, double effectCostMultiplier)
        {
            double result = 0;
            for (const ESM::IndexedENAMstruct& effect : record.mEffects.mList)
            {
                const ESM::MagicEffect* magicEffect
                    = findRecord(data.mMagicEffects, effect.mData.mEffectID);
                if (magicEffect == nullptr)
                    throw std::runtime_error("magic content references an unknown effect");
                result += effectCost(
                    effect.mData, *magicEffect, effectCostMultiplier);
            }
            return std::round(result);
        }
    }

    std::optional<CanonicalPlayerCharacter> deriveCanonicalPlayerCharacter(
        const CanonicalCharacterContent& content, const ESM::NPC& appearance,
        const ESM::Class& selectedClass, const std::string& birthsign, std::string& error)
    {
        error.clear();
        const auto reject = [&error](const char* reason) -> std::optional<CanonicalPlayerCharacter> {
            error = reason;
            return std::nullopt;
        };
        if (!content.records || !std::isfinite(content.baseMagickaMultiplier)
            || content.baseMagickaMultiplier < 0)
            return reject("canonical character content is unavailable");
        const auto& data = *content.records;
        const ESM::Race* race = findRecord(data.mRaces, appearance.mRace);
        if (!race || (race->mData.mFlags & ESM::Race::Playable) == 0)
            return reject("character race is unknown or not playable");
        const ESM::Class* characterClass = selectedClass.mId.empty()
            ? &selectedClass : findRecord(data.mClasses, selectedClass.mId);
        if (!characterClass || !characterClass->mData.mIsPlayable
            || characterClass->mData.mSpecialization < ESM::Class::Combat
            || characterClass->mData.mSpecialization > ESM::Class::Stealth)
            return reject("character class is unknown or invalid");
        const auto& classData = characterClass->mData;
        std::array<bool, 8> favored{};
        std::array<bool, 27> classSkills{};
        for (const auto& attribute : classData.mAttribute)
        {
            const int index = ESM::Attribute::refIdToIndex(attribute);
            if (index < 0 || index >= 8 || favored[index])
                return reject("character class has invalid or duplicate favored attributes");
            favored[index] = true;
        }
        for (const auto* group : { &classData.mMinorSkills, &classData.mMajorSkills })
            for (const auto& skill : *group)
            {
                const int index = ESM::Skill::refIdToIndex(skill);
                if (index < 0 || index >= 27 || classSkills[index])
                    return reject("character class has invalid or duplicate skills");
                classSkills[index] = true;
            }
        const ESM::BirthSign* sign = birthsign.empty() ? nullptr
            : findRecord(data.mBirthSigns, ESM::RefId::stringRefId(birthsign));
        if (!birthsign.empty() && !sign)
            return reject("character birthsign is unknown");

        CanonicalPlayerCharacter result;
        // Player creation deliberately has no NPC level scaling or clamp to100.
        for (int index = 0; index < 8; ++index)
            result.progression.attributes[index].base = race->mData.getAttribute(
                ESM::Attribute::indexToRefId(index), appearance.isMale()) + (favored[index] ? 10 : 0);
        for (int index = 0; index < 27; ++index)
        {
            const auto id = ESM::Skill::indexToRefId(index);
            const ESM::Skill* skill = findRecord(data.mSkills, id);
            if (!skill)
                return reject("canonical character skill definitions are incomplete");
            float value = 5;
            const auto bonus = std::find_if(race->mData.mBonus.begin(), race->mData.mBonus.end(),
                [&id](const auto& entry) { return entry.mSkill == id; });
            if (bonus != race->mData.mBonus.end()) value += bonus->mBonus;
            for (std::size_t i = 0; i < classData.mMinorSkills.size(); ++i)
            {
                if (classData.mMinorSkills[i] == id) value += 10;
                if (classData.mMajorSkills[i] == id) value += 25;
            }
            if (skill->mData.mSpecialization == classData.mSpecialization) value += 5;
            result.progression.skills[index].base = value;
        }

        // buildPlayer updates health before the first actor update applies
        // racial/birthsign abilities to base values.
        const float initialHealth = std::floor(0.5f * (result.progression.attributes[0].base
            + result.progression.attributes[5].base));
        float magickaFactor = content.baseMagickaMultiplier;
        std::unordered_set<ESM::RefId> appliedAbilities;
        const auto abilities = [&](const ESM::SpellList& powers) {
            for (const auto& id : powers.mList)
            {
                const ESM::Spell* spell = findRecord(data.mSpells, id);
                if (!spell || spell->mData.mType != ESM::Spell::ST_Ability
                    || !appliedAbilities.insert(id).second) continue;
                for (const auto& indexed : spell->mEffects.mList)
                {
                    const auto& effect = indexed.mData;
                    // These need application-order/current-resource handling
                    // beyond the supported starting passive-stat formulas.
                    if (effect.mEffectID == ESM::MagicEffect::DamageAttribute
                        || effect.mEffectID == ESM::MagicEffect::DamageSkill
                        || effect.mEffectID == ESM::MagicEffect::RestoreAttribute
                        || effect.mEffectID == ESM::MagicEffect::RestoreSkill
                        || effect.mEffectID == ESM::MagicEffect::AbsorbAttribute
                        || effect.mEffectID == ESM::MagicEffect::AbsorbSkill
                        || effect.mEffectID == ESM::MagicEffect::DamageHealth
                        || effect.mEffectID == ESM::MagicEffect::DamageMagicka
                        || effect.mEffectID == ESM::MagicEffect::DamageFatigue
                        || effect.mEffectID == ESM::MagicEffect::DrainHealth
                        || effect.mEffectID == ESM::MagicEffect::DrainMagicka
                        || effect.mEffectID == ESM::MagicEffect::DrainFatigue
                        || effect.mEffectID == ESM::MagicEffect::FortifyHealth
                        || effect.mEffectID == ESM::MagicEffect::FortifyMagicka
                        || effect.mEffectID == ESM::MagicEffect::FortifyFatigue
                        || effect.mEffectID == ESM::MagicEffect::RestoreHealth
                        || effect.mEffectID == ESM::MagicEffect::RestoreMagicka
                        || effect.mEffectID == ESM::MagicEffect::RestoreFatigue
                        || effect.mEffectID == ESM::MagicEffect::AbsorbHealth
                        || effect.mEffectID == ESM::MagicEffect::AbsorbMagicka
                        || effect.mEffectID == ESM::MagicEffect::AbsorbFatigue
                        || effect.mEffectID == ESM::MagicEffect::FireDamage
                        || effect.mEffectID == ESM::MagicEffect::FrostDamage
                        || effect.mEffectID == ESM::MagicEffect::ShockDamage
                        || effect.mEffectID == ESM::MagicEffect::Poison
                        || effect.mEffectID == ESM::MagicEffect::SunDamage)
                    {
                        error = "unsupported resource-changing starting ability";
                        return false;
                    }
                    const bool attribute = effect.mEffectID == ESM::MagicEffect::FortifyAttribute
                        || effect.mEffectID == ESM::MagicEffect::DrainAttribute;
                    const bool skill = effect.mEffectID == ESM::MagicEffect::FortifySkill
                        || effect.mEffectID == ESM::MagicEffect::DrainSkill;
                    if (!attribute && !skill
                        && effect.mEffectID != ESM::MagicEffect::FortifyMaximumMagicka) continue;
                    if (effect.mMagnMin < 0 || effect.mMagnMin != effect.mMagnMax)
                    {
                        error = "nonconstant starting stat abilities are unsupported";
                        return false;
                    }
                    const float magnitude = effect.mMagnMin;
                    if (attribute)
                    {
                        const int index = ESM::Attribute::refIdToIndex(effect.mAttribute);
                        if (index < 0 || index >= 8) return false;
                        auto& stat = result.progression.attributes[index];
                        if (effect.mEffectID == ESM::MagicEffect::FortifyAttribute) stat.base += magnitude;
                        else stat.damage += magnitude;
                    }
                    else if (skill)
                    {
                        const int index = ESM::Skill::refIdToIndex(effect.mSkill);
                        if (index < 0 || index >= 27) return false;
                        auto& stat = result.progression.skills[index];
                        if (effect.mEffectID == ESM::MagicEffect::FortifySkill) stat.base += magnitude;
                        else stat.damage += magnitude;
                    }
                    else magickaFactor += magnitude * 0.1f;
                }
            }
            return true;
        };
        if (!abilities(race->mPowers) || (sign && !abilities(sign->mPowers)))
            return reject(error.empty() ? "invalid starting stat ability" : error.c_str());
        const auto modified = [&](ESM::RefId id) {
            const auto& stat = result.progression.attributes[ESM::Attribute::refIdToIndex(id)];
            return std::max(0.0f, stat.base + stat.modifier - stat.damage);
        };
        result.dynamicBases = { initialHealth,
            modified(ESM::Attribute::Intelligence) * magickaFactor,
            modified(ESM::Attribute::Strength) + modified(ESM::Attribute::Willpower)
                + modified(ESM::Attribute::Agility) + modified(ESM::Attribute::Endurance) };
        mechanics::PlayerProgressionLedger validation(1);
        if (!validation.set(1, result.progression).applied())
            return reject("derived character progression is outside canonical bounds");
        for (std::size_t index = 0; index < 3; ++index)
        {
            result.dynamicMaximums[index] = result.dynamicBases[index];
            if (!std::isfinite(result.dynamicBases[index]) || result.dynamicBases[index] < 0
                || result.dynamicBases[index] > mechanics::SpellResolver::MaximumStatValue
                || !std::isfinite(result.dynamicMaximums[index])
                || result.dynamicMaximums[index] > mechanics::SpellResolver::MaximumStatValue)
                return reject("derived character resources are outside canonical bounds");
        }
        if (result.dynamicMaximums[0] <= 0)
            return reject("derived character has no starting health");
        return result;
    }

    CanonicalMagicContent loadCanonicalMagicContent(
        const MagicContentOptions& options)
    {
        if (options.dataDirectories.empty() || options.contentFiles.empty())
            throw std::runtime_error("canonical magic content paths are empty");
        if (!std::isfinite(options.maximumTouchRange)
            || options.maximumTouchRange <= 0
            || !std::isfinite(options.maximumTargetRange)
            || options.maximumTargetRange <= 0)
        {
            throw std::runtime_error("canonical magic ranges must be positive");
        }

        const Files::Collections collections(options.dataDirectories);
        ESM::ReadersCache readers(options.contentFiles.size());
        ToUTF8::Utf8Encoder encoder(ToUTF8::calculateEncoding(options.encoding));
        EsmLoader::Query query;
        query.mLoadGameSettings = true;
        query.mLoadActorMagic = true;
        query.mLoadMagic = true;
        query.mLoadCells = true;
        EsmLoader::EsmData data = EsmLoader::loadEsmData(query,
            options.contentFiles, collections, readers, &encoder);
        const double effectCostMultiplier
            = EsmLoader::getGameSetting(data.mGameSettings,
                "fEffectCostMult").getFloat();
        if (!std::isfinite(effectCostMultiplier) || effectCostMultiplier < 0)
            throw std::runtime_error("fEffectCostMult is invalid");
        const double npcMagickaMultiplier = EsmLoader::getGameSetting(
            data.mGameSettings, "fNPCbaseMagickaMult").getFloat();
        if (!std::isfinite(npcMagickaMultiplier) || npcMagickaMultiplier < 0)
            throw std::runtime_error("fNPCbaseMagickaMult is invalid");

        CanonicalMagicContent result;
        result.fatigueBase = EsmLoader::getGameSetting(
            data.mGameSettings, "fFatigueBase").getFloat();
        result.fatigueMultiplier = EsmLoader::getGameSetting(
            data.mGameSettings, "fFatigueMult").getFloat();
        if (!std::isfinite(result.fatigueBase)
            || !std::isfinite(result.fatigueMultiplier))
        {
            throw std::runtime_error("canonical fatigue settings are invalid");
        }
        result.unarmedMinimum = EsmLoader::getGameSetting(data.mGameSettings, "fMinHandToHandMult").getFloat();
        result.unarmedMaximum = EsmLoader::getGameSetting(data.mGameSettings, "fMaxHandToHandMult").getFloat();
        result.unarmedHealth = EsmLoader::getGameSetting(data.mGameSettings, "fHandtoHandHealthPer").getFloat();
        // Match real-time restoration, which differs from the resting formula.
        result.fatigueRecoveryBase = EsmLoader::getGameSetting(data.mGameSettings, "fFatigueReturnBase").getFloat();
        result.fatigueRecoveryPerEndurance = EsmLoader::getGameSetting(data.mGameSettings, "fFatigueReturnMult").getFloat();
        result.actorTemplates = makeActorTemplates(data, npcMagickaMultiplier);
        for (const ESM::Cell& cell : data.mCells)
        {
            std::map<ESM::RefNum, mechanics::ActorRecoveryAnchor> anchors;
            for (std::size_t index = 0; index < cell.mContextList.size(); ++index)
            {
                auto reader = readers.get(static_cast<std::size_t>(cell.mContextList[index].index));
                cell.restore(*reader, static_cast<int>(index));
                ESM::CellRef reference;
                ESM::MovedCellRef movedReference;
                bool deleted = false, moved = false;
                while (ESM::Cell::getNextRef(*reader, reference, deleted, movedReference, moved))
                {
                    anchors.erase(reference.mRefNum);
                    if (deleted || moved || findRecord(data.mNpcs, reference.mRefID) == nullptr)
                        continue;
                    // Water is legitimate for some creatures, so automatic dry
                    // recovery anchors are restricted to placed NPCs on land.
                    if ((cell.isExterior() || (cell.mData.mFlags & ESM::Cell::HasWater))
                        && reference.mPos.pos[2] <= cell.mWater)
                        continue;
                    mechanics::ActorRecoveryAnchor anchor;
                    anchor.identity = { cell.getShortDescription(), reference.mRefNum.mIndex, 0 };
                    anchor.refId = canonicalId(reference.mRefID);
                    anchor.transform.position = { reference.mPos.pos[0], reference.mPos.pos[1], reference.mPos.pos[2] };
                    anchor.transform.rotation = { reference.mPos.rot[0], reference.mPos.rot[1], reference.mPos.rot[2] };
                    anchors.emplace(reference.mRefNum, std::move(anchor));
                }
            }
            // The current actor wire identity lacks a content-file index. Avoid
            // ambiguous reference indices instead of guessing a recovery point.
            std::map<std::uint32_t, unsigned> counts;
            for (const auto& [ref, anchor] : anchors)
                ++counts[ref.mIndex];
            for (auto& [ref, anchor] : anchors)
                if (counts[ref.mIndex] == 1)
                    result.recoveryAnchors.push_back(std::move(anchor));
        }
        result.definitions.reserve(data.mSpells.size()
            + data.mPotions.size() + data.mIngredients.size()
            + data.mEnchantedItems.size());
        for (const ESM::Spell& spell : data.mSpells)
        {
            if (spell.mData.mType != ESM::Spell::ST_Spell
                && spell.mData.mType != ESM::Spell::ST_Power)
                continue;
            mechanics::SpellDefinition definition;
            definition.id = canonicalId(spell.mId);
            definition.displayName = spell.mName.empty()
                ? definition.id : spell.mName;
            definition.magickaCost
                = (spell.mData.mFlags & ESM::Spell::F_Autocalc) != 0
                ? automaticCost(spell, data, effectCostMultiplier)
                : std::max(0, spell.mData.mCost);
            definition.alwaysSucceeds
                = (spell.mData.mFlags & ESM::Spell::F_Always) != 0;
            definition.effects
                = makeEffects(spell, data, effectCostMultiplier, options);
            if (!definition.effects.empty())
                result.definitions.push_back(std::move(definition));
        }

        for (const ESM::Potion& potion : data.mPotions)
        {
            mechanics::SpellDefinition definition;
            definition.id = canonicalId(potion.mId);
            definition.displayName = potion.mName.empty()
                ? definition.id : potion.mName;
            definition.sourceKind = mechanics::SpellSourceKind::Item;
            definition.alwaysSucceeds = true;
            definition.stacking = true;
            definition.effects = makeEffects(
                potion, data, effectCostMultiplier, options);
            if (definition.effects.empty())
                continue;
            result.consumableItems.insert(definition.id);
            result.directConsumableItems.insert(definition.id);
            result.definitions.push_back(std::move(definition));
        }

        for (const ESM::Ingredient& ingredient : data.mIngredients)
        {
            const ESM::RefId& effectId = ingredient.mData.mEffectID[0];
            if (effectId.empty())
                continue;
            const ESM::MagicEffect* magicEffect
                = findRecord(data.mMagicEffects, effectId);
            if (magicEffect == nullptr)
                throw std::runtime_error("ingredient references an unknown effect");

            ESM::ENAMstruct effect{};
            effect.mEffectID = effectId;
            effect.mSkill = ingredient.mData.mSkills[0];
            effect.mAttribute = ingredient.mData.mAttributes[0];
            effect.mRange = ESM::RT_Self;
            effect.mDuration = 1;
            effect.mMagnMin = 1;
            effect.mMagnMax = 1;

            mechanics::SpellDefinition definition;
            definition.id = canonicalId(ingredient.mId);
            definition.displayName = ingredient.mName.empty()
                ? definition.id : ingredient.mName;
            definition.sourceKind = mechanics::SpellSourceKind::Item;
            definition.stacking = true;
            definition.ingredient = true;
            definition.ingredientHasMagnitude
                = (magicEffect->mData.mFlags
                    & ESM::MagicEffect::NoMagnitude) == 0;
            definition.ingredientHasDuration
                = (magicEffect->mData.mFlags
                    & ESM::MagicEffect::NoDuration) == 0;
            definition.ingredientEffectBaseCost
                = magicEffect->mData.mBaseCost;
            definition.effects.push_back(makeEffect(
                effect, *magicEffect, effectCostMultiplier, options));
            result.consumableItems.insert(definition.id);
            result.directConsumableItems.insert(definition.id);
            result.definitions.push_back(std::move(definition));
        }

        for (const EsmLoader::EnchantedItem& item : data.mEnchantedItems)
        {
            const ESM::Enchantment* enchantment
                = findRecord(data.mEnchantments, item.mEnchantment);
            if (enchantment == nullptr
                || (enchantment->mData.mType != ESM::Enchantment::CastOnce
                    && enchantment->mData.mType != ESM::Enchantment::WhenUsed))
                continue;
            mechanics::SpellDefinition definition;
            definition.id = canonicalId(item.mId);
            definition.displayName = definition.id;
            definition.sourceKind = mechanics::SpellSourceKind::Item;
            definition.itemChargeCost = item.mConsumable ? 0
                : ((enchantment->mData.mFlags & ESM::Enchantment::Autocalc) != 0
                    ? automaticCost(*enchantment, data, effectCostMultiplier)
                    : std::max(0, enchantment->mData.mCost));
            definition.itemMaximumCharge = item.mConsumable ? 0
                : std::max(0, enchantment->mData.mCharge);
            definition.alwaysSucceeds = true;
            definition.effects = makeEffects(
                *enchantment, data, effectCostMultiplier, options);
            if (definition.effects.empty())
                continue;
            if (item.mConsumable)
                result.consumableItems.insert(definition.id);
            result.definitions.push_back(std::move(definition));
        }
        result.characterCreation.baseMagickaMultiplier = EsmLoader::getGameSetting(
            data.mGameSettings, "fPCbaseMagickaMult").getFloat();
        auto characterRecords = std::make_shared<EsmLoader::EsmData>();
        characterRecords->mRaces = std::move(data.mRaces);
        characterRecords->mClasses = std::move(data.mClasses);
        characterRecords->mSkills = std::move(data.mSkills);
        characterRecords->mBirthSigns = std::move(data.mBirthSigns);
        characterRecords->mSpells = std::move(data.mSpells);
        result.characterCreation.records = std::move(characterRecords);
        return result;
    }
}
