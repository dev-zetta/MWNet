#ifndef OPENMW_NETWORKING_HPP
#define OPENMW_NETWORKING_HPP
#include <components/openmw-mp/Discovery/Client.hpp>


#include <components/openmw-mp/Controllers/SystemPacketController.hpp>
#include <components/openmw-mp/Controllers/PlayerPacketController.hpp>
#include <components/openmw-mp/Controllers/ActorPacketController.hpp>
#include <components/openmw-mp/Controllers/ObjectPacketController.hpp>
#include <components/openmw-mp/Controllers/WorldstatePacketController.hpp>
#include <components/openmw-mp/Packets/PacketPreInit.hpp>
#include <components/openmw-mp/Mechanics/MovementValidator.hpp>
#include <components/openmw-mp/Mechanics/PlayerLifecycle.hpp>
#include <components/openmw-mp/Mechanics/InventoryAcknowledgementLedger.hpp>
#include <components/openmw-mp/Mechanics/InventoryLedger.hpp>
#include <components/openmw-mp/Mechanics/ItemUseValidator.hpp>
#include <components/openmw-mp/Mechanics/EquipmentLedger.hpp>
#include <components/openmw-mp/Mechanics/CombatResolver.hpp>
#include <components/openmw-mp/Mechanics/ActiveEffectLedger.hpp>
#include <components/openmw-mp/Mechanics/ActorMagicRegistry.hpp>
#include <components/openmw-mp/Mechanics/ActorStateLedger.hpp>
#include <components/openmw-mp/Mechanics/ActorRecovery.hpp>
#include <components/openmw-mp/Mechanics/CastIntentValidator.hpp>
#include <components/openmw-mp/Mechanics/JusticeLedger.hpp>
#include <components/openmw-mp/Mechanics/ObjectStateLedger.hpp>
#include <components/openmw-mp/Mechanics/PlayerProgressionLedger.hpp>
#include <components/openmw-mp/Mechanics/ShapeshiftLedger.hpp>
#include <components/openmw-mp/Mechanics/SpellbookLedger.hpp>
#include <components/openmw-mp/Mechanics/SpellResolver.hpp>
#include <components/openmw-mp/Metrics/ServerMetrics.hpp>
#include <components/openmw-mp/Persistence/PersistenceService.hpp>
#include <components/openmw-mp/Security/ServerAuthenticationService.hpp>
#include <components/openmw-mp/Session/AuthorityLease.hpp>
#include <components/openmw-mp/Transport/ApplicationPacketDispatcher.hpp>
#include <components/openmw-mp/Transport/ApplicationPacketReceiver.hpp>
#include <components/openmw-mp/Transport/GameEndpoint.hpp>
#include "Player.hpp"

#include <filesystem>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace  mwmp
{
    struct CanonicalCharacterContent;
    class Networking
    {
    public:
        Networking(transport::GameEndpoint& endpoint,
            const std::filesystem::path& credentialDirectory,
            const std::filesystem::path& legacyPlayerDirectory,
            unsigned int maximumConnections, unsigned short port,
            double movementMaximumSpeed, unsigned int movementViolationLimit);
        ~Networking();

        void newPlayer(mwmp::transport::TransportConnectionId guid);
        void disconnectPlayer(mwmp::transport::TransportConnectionId guid);
        void kickPlayer(mwmp::transport::TransportConnectionId guid, bool sendNotification = true);
        
        void banAddress(const char *ipAddress);
        void unbanAddress(const char *ipAddress);
        std::string getPeerAddress(mwmp::transport::TransportConnectionId guid) const;

        void processSystemPacket(const transport::ReceivedApplicationPacket& packet);
        void processPlayerPacket(const transport::ReceivedApplicationPacket& packet);
        void processActorPacket(const transport::ReceivedApplicationPacket& packet);
        void processObjectPacket(const transport::ReceivedApplicationPacket& packet);
        void processWorldstatePacket(const transport::ReceivedApplicationPacket& packet);
        void update(const transport::ReceivedApplicationPacket& packet);

        unsigned short numberOfConnections() const;
        unsigned int maxConnections() const;
        int getAvgPing(transport::TransportConnectionId connection) const;
        unsigned short getPort() const;

        int mainLoop();
        void setAnnouncer(discovery::Announcer* announcer, discovery::Listing listing)
        { mAnnouncer = announcer; mDiscoveryListing = std::move(listing); }

        void stopServer(int code);

        SystemPacketController *getSystemPacketController() const;
        PlayerPacketController *getPlayerPacketController() const;
        ActorPacketController *getActorPacketController() const;
        ObjectPacketController *getObjectPacketController() const;
        WorldstatePacketController *getWorldstatePacketController() const;

        BaseActorList *getReceivedActorList();
        BaseObjectList *getReceivedObjectList();
        BaseWorldstate *getReceivedWorldstate();

        int getCurrentMpNum();
        void setCurrentMpNum(int value);
        int incrementMpNum();

        bool getDataFileEnforcementState();
        void setDataFileEnforcementState(bool state);

        bool getScriptErrorIgnoringState();
        void setScriptErrorIgnoringState(bool state);

        bool setServerPassword(std::string_view password, std::string& error);
        bool setServerPasswordHash(std::string passwordHash, std::string& error);
        bool isPassworded() const;
        bool installSpellDefinitions(
            const std::vector<mechanics::SpellDefinition>& definitions);
        void setCharacterCreationContent(std::shared_ptr<const CanonicalCharacterContent> content)
        { mCharacterCreationContent = std::move(content); }
        bool finalizePlayerCharacter(Player& player, std::string& error);
        bool installActorMagicTemplates(
            const std::vector<mechanics::ActorMagicTemplate>& actors);
        bool installActorRecoveryAnchors(const std::vector<mechanics::ActorRecoveryAnchor>& anchors)
        { return mActorRecovery.install(anchors); }
        void setConsumableMagicItems(std::unordered_set<std::string> itemIds);
        void setDirectConsumableMagicItems(std::unordered_set<std::string> itemIds);
        void setSpellFatigueFormula(double base, double multiplier);
        void setUnarmedFormula(double minimum, double maximum, double health, double recoveryBase, double recoveryMultiplier);
        bool configureUnarmedCombat(mechanics::CombatantId attacker, mechanics::CombatantId target,
            bool unarmed, double skill, double endurance);

        std::optional<session::AuthorityLease> assignActorAuthority(
            const ESM::Cell& cell, mwmp::transport::TransportConnectionId owner);
        bool validateActorAuthority(const BaseActorList& actorList);
        void renewActorAuthority(BaseActorList& actorList);
        bool releaseActorAuthority(const ESM::Cell& cell, mwmp::transport::TransportConnectionId owner,
            std::uint64_t leaseId);
        bool validatePlayerMovement(Player& player, const BasePlayer& incoming);
        bool validatePlayerCellChange(Player& player, const BasePlayer& incoming);
        bool commitPlayerCellChange(Player& player);
        void cancelPlayerCellChange(Player& player) noexcept;
        bool authorizePlayerMovement(const Player& player, double tolerance = 128.0);
        void resetPlayerMovement(std::uint64_t connection) noexcept;
        bool acceptPlayerDeath(Player& player);
        bool publishCanonicalPlayerDeath(Player& player, const Target& killer);
        bool beginPlayerRespawn(Player& player, std::uint32_t respawnType);
        void clearPlayerTemporaryEffects(Player& player);
        bool acknowledgePlayerRespawn(Player& player, const BasePlayer& incoming);
        bool validatePlayerInventory(Player& player, const BasePlayer& incoming);
        bool isPlayerInventoryAcknowledgement(const Player& player);
        bool validatePlayerItemUse(Player& player, const BasePlayer& incoming);
        bool isDirectConsumableMagicItem(std::string_view itemId) const noexcept;
        bool resolvePlayerItemUse(Player& player, std::string& rejectionReason);
        bool commitPlayerInventory(Player& player);
        bool applyServerInventoryChanges(Player& player);
        bool validatePlayerSpellbook(Player& player, const BasePlayer& incoming);
        bool commitPlayerSpellbook(Player& player);
        bool applyServerPlayerSpellbook(Player& player);
        bool validatePlayerEquipment(Player& player, const BasePlayer& incoming);
        bool commitPlayerEquipment(Player& player);
        bool applyServerPlayerEquipment(Player& player);
        bool validateContainerAction(Player& player, const BaseObjectList& incoming);
        bool commitContainerAction(Player& player, const BaseObjectList& incoming);
        bool seedServerContainerInventory(const BaseObjectList& objectList);
        bool validateObjectPlace(Player& player, const BaseObjectList& incoming);
        bool prepareObjectPlace(Player& player, BaseObjectList& objectList);
        bool commitObjectPlace(Player& player);
        void cancelObjectPlace(Player& player) noexcept;
        bool seedServerObjectState(const BaseObjectList& objectList);
        bool validateObjectMutation(Player& player, const BaseObjectList& incoming,
            mechanics::ObjectMutationKind kind);
        bool validateObjectActivation(Player& player, const BaseObjectList& incoming);
        bool validateObjectSpawn(Player& player, const BaseObjectList& incoming);
        bool prepareObjectMutationIds(Player& player, BaseObjectList& objectList);
        bool commitObjectMutation(Player& player);
        void cancelObjectMutation(Player& player) noexcept;
        bool validatePlayerActiveEffects(Player& player, const BasePlayer& incoming);
        bool applyServerPlayerActiveEffects(Player& player);
        bool validateActorActiveEffects(Player& player, const BaseActorList& incoming);
        bool applyServerActorActiveEffects(const BaseActorList& actorList);
        bool validateActorEquipment(Player& player, const BaseActorList& incoming);
        bool commitActorEquipment(Player& player, BaseActorList& actorList);
        bool applyServerActorEquipment(BaseActorList& actorList);
        bool validateActorAi(Player& player, const BaseActorList& incoming);
        bool commitActorAi(Player& player, BaseActorList& actorList);
        bool applyServerActorAi(BaseActorList& actorList);
        bool finishActorAiIntent(Player& player) noexcept;
        bool validateActorList(Player& player, const BaseActorList& incoming);
        bool commitActorList(Player& player, BaseActorList& actorList);
        bool applyServerActorList(BaseActorList& actorList);
        bool validateActorPositions(Player& player, const BaseActorList& incoming);
        bool commitActorPositions(Player& player, BaseActorList& actorList);
        bool validateActorCellChanges(Player& player, const BaseActorList& incoming);
        bool commitActorCellChanges(Player& player, BaseActorList& actorList);
        bool validatePlayerCast(Player& player, const BasePlayer& incoming);
        void sanitizePlayerCast(Player& player) noexcept;
        bool resolvePlayerCast(Player& player, std::string& rejectionReason,
            const mechanics::InventoryItem* requestedItem = nullptr);
        bool validateActorCasts(Player& player, const BaseActorList& incoming);
        void sanitizeActorCast(BaseActor& actor) noexcept;
        bool resolveActorCast(Player& player, BaseActorList& actorList,
            std::size_t actorIndex, std::optional<BaseActor>& actorDeath,
            std::string& rejectionReason);
        bool validatePlayerBounty(Player& player, const BasePlayer& incoming);
        bool commitPlayerBounty(Player& player);
        bool applyServerPlayerBounty(Player& player);
        bool isPlayerBountyIntentPending(const Player& player) const noexcept;
        void cancelPlayerBountyIntent(Player& player) noexcept;
        bool beginPlayerJail(Player& player, std::uint32_t days,
            bool ignoreTeleportation, bool ignoreSkillIncreases,
            std::string progressText, std::string endText);
        bool validatePlayerJailCompletion(
            Player& player, const BasePlayer& incoming);
        bool completePlayerJail(Player& player);
        bool validatePlayerShapeshift(Player& player, const BasePlayer& incoming);
        bool commitPlayerShapeshift(Player& player);
        bool applyServerPlayerShapeshift(Player& player);
        bool isPlayerShapeshiftIntentPending(const Player& player) const noexcept;
        void cancelPlayerShapeshiftIntent(Player& player) noexcept;
        bool validatePlayerAttributes(Player& player, const BasePlayer& incoming);
        bool commitPlayerAttributes(Player& player);
        bool applyServerPlayerAttributes(Player& player);
        bool isPlayerAttributeIntentPending(const Player& player) const noexcept;
        void cancelPlayerAttributeIntent(Player& player) noexcept;
        bool validatePlayerSkills(Player& player, const BasePlayer& incoming);
        bool commitPlayerSkills(Player& player);
        bool applyServerPlayerSkills(Player& player);
        bool isPlayerSkillIntentPending(const Player& player) const noexcept;
        void cancelPlayerSkillIntent(Player& player) noexcept;
        bool validatePlayerLevel(Player& player, const BasePlayer& incoming);
        bool commitPlayerLevel(Player& player);
        bool applyServerPlayerLevel(Player& player);
        bool isPlayerLevelIntentPending(const Player& player) const noexcept;
        void cancelPlayerLevelIntent(Player& player) noexcept;
        bool validatePlayerStats(Player& player, const BasePlayer& incoming);
        bool reconcilePlayerStats(Player& player);
        bool applyServerPlayerStats(Player& player);
        bool validateActorStats(Player& player, const BaseActorList& incoming);
        bool reconcileActorStats(Player& player, BaseActorList& incoming);
        bool applyServerActorStats(BaseActorList& actorList);
        bool validatePlayerAttack(Player& player, const BasePlayer& incoming);
        void sanitizePlayerAttack(Player& player) noexcept;
        bool resolvePlayerAttack(Player& player, std::string& rejectionReason);
        bool validateActorAttacks(Player& player, const BaseActorList& incoming);
        void sanitizeActorAttack(BaseActor& actor) noexcept;
        bool resolveActorAttack(Player& player, BaseActorList& actorList,
            std::size_t actorIndex, std::optional<BaseActor>& actorDeath,
            std::string& rejectionReason);
        void rejectActorDeathClaims(Player& player, const BaseActorList& incoming);
        persistence::QueueDecision queuePersistenceWrite(
            std::filesystem::path path, std::string_view contents);
        persistence::QueueDecision queuePersistenceWrite(
            std::filesystem::path path, std::span<const std::byte> contents,
            persistence::AtomicWriteOptions options);
        void flushPersistence();

        static const Networking &get();
        static Networking *getPtr();

        void postInit();

        PacketPreInit::PluginContainer &getSamples();
    private:
        bool preInit(const transport::ReceivedApplicationPacket& packet);
        void processTransportEvent(transport::TransportEvent event);
        void processApplicationMessage(transport::TransportMessage message);
        void processAuthenticationMessage(transport::TransportMessage message);
        void advanceActiveEffects(double elapsedSeconds);
        void eraseRemovedActorState(
            const std::vector<mechanics::ActorIdentity>& previousActors);
        bool validActorAiTargets(const BaseActorList& actorList) const;
        bool sendAuthenticationResponse(transport::TransportConnectionId connection,
            const security::AuthenticationResponse& response);
        void disconnectTransport(transport::TransportConnectionId connection,
            const char* reason);
        static Networking *sThis;

        discovery::Announcer* mAnnouncer = nullptr;
        discovery::Listing mDiscoveryListing;
        std::string mDiscoveryStatus;
        std::chrono::steady_clock::time_point mDiscoveryNextUpdate{};
        TPlayers *players;
        transport::GameEndpoint& mEndpoint;
        metrics::ServerMetrics mMetrics;
        transport::ApplicationPacketDispatcher mDispatcher;
        transport::ApplicationPacketReceiver mReceiver;
        security::ServerAuthenticationService mAuthentication;
        persistence::PersistenceService mPersistenceService;
        session::AuthorityLeaseManager mAuthorityLeases;
        mechanics::MovementValidator mMovementValidator;
        mechanics::PlayerLifecycle mPlayerLifecycle;
        mechanics::InventoryAcknowledgementLedger mInventoryAcknowledgements;
        mechanics::InventoryLedger mInventoryLedger;
        mechanics::EquipmentLedger mEquipmentLedger;
        mechanics::CombatResolver mCombatResolver;
        mechanics::ActiveEffectLedger mActiveEffectLedger;
        mechanics::ActorMagicRegistry mActorMagicRegistry;
        mechanics::ActorStateLedger mActorStateLedger;
        mechanics::ActorRecovery mActorRecovery;
        mechanics::CastIntentValidator mCastIntentValidator;
        mechanics::JusticeLedger mJusticeLedger;
        mechanics::ObjectStateLedger mObjectStateLedger;
        mechanics::PlayerProgressionLedger mProgressionLedger;
        std::shared_ptr<const CanonicalCharacterContent> mCharacterCreationContent;
        mechanics::ShapeshiftLedger mShapeshiftLedger;
        mechanics::SpellbookLedger mSpellbookLedger;
        mechanics::SpellResolver mSpellResolver;
        std::unordered_set<std::string> mConsumableMagicItems;
        std::unordered_set<std::string> mDirectConsumableMagicItems;
        double mUnarmedMinimum = 0.1, mUnarmedMaximum = 0.5, mUnarmedHealth = 0.1;
        double mFatigueRecoveryBase = 2;
        double mFatigueRecoveryPerEndurance = 0.02;
        double mSpellFatigueBase = 1;
        double mSpellFatigueMultiplier = 0;
        struct PreviousAuthorityGrace
        {
            std::uint64_t owner = 0;
            std::uint64_t leaseId = 0;
            session::AuthorityLeaseManager::Clock::time_point until{};
        };
        std::unordered_map<std::string, PreviousAuthorityGrace> mPreviousCellAuthority;
        std::unordered_set<std::uint64_t> mAuthenticatedConnections;
        std::unordered_map<std::string, std::uint64_t> mActiveAccounts;
        std::unordered_map<std::uint64_t, std::string> mConnectionAccounts;
        std::unordered_map<std::uint64_t, unsigned int> mAuthorityViolations;
        std::unordered_map<std::uint64_t, unsigned int> mMovementViolations;
        std::unordered_map<std::uint64_t, unsigned int> mLifecycleViolations;
        std::unordered_map<std::uint64_t, unsigned int> mInventoryViolations;
        std::unordered_map<std::uint64_t, unsigned int> mCombatViolations;
        std::unordered_map<std::uint64_t, unsigned int> mActiveEffectViolations;
        std::unordered_map<std::uint64_t, unsigned int> mActorStateViolations;
        std::unordered_map<std::uint64_t, unsigned int> mCastViolations;
        std::unordered_map<std::uint64_t, unsigned int> mSpellbookViolations;
        std::unordered_map<std::uint64_t, unsigned int> mJusticeViolations;
        std::unordered_map<std::uint64_t, unsigned int> mObjectViolations;
        std::unordered_map<std::uint64_t, std::int64_t> mPendingPlayerBounties;
        std::unordered_set<std::uint64_t> mPendingPlayerShapeshifts;
        std::unordered_map<std::uint64_t, unsigned int> mShapeshiftViolations;
        std::unordered_set<std::uint64_t> mPendingPlayerAttributes;
        std::unordered_set<std::uint64_t> mPendingPlayerSkills;
        std::unordered_set<std::uint64_t> mPendingPlayerLevels;
        std::unordered_map<std::uint64_t, unsigned int> mProgressionViolations;
        struct PendingPlayerCellChange
        {
            ESM::Cell cell;
            ESM::Position previousCellPosition;
            ESM::Position position;
            bool isChangingRegion = false;
        };
        std::unordered_map<std::uint64_t, PendingPlayerCellChange>
            mPendingPlayerCellChanges;
        std::unordered_map<std::uint64_t, std::vector<mechanics::ObjectMutation>>
            mPendingObjectPlacements;
        std::unordered_map<std::uint64_t, std::vector<mechanics::ObjectMutation>>
            mPendingObjectMutations;
        std::unordered_map<std::uint64_t,
            std::vector<mechanics::ActorAiUpdate>> mAcceptedActorAiIntents;
        std::unordered_set<std::uint64_t> mRelayedActorAiIntents;
        std::unordered_set<std::string> mBannedAddresses;
        unsigned int mMaximumConnections;
        unsigned short mPort;
        double mMovementMaximumSpeed;
        unsigned int mMovementViolationLimit;
        std::uint64_t mCurrentApplicationSequence = 0;

        BaseSystem baseSystem;
        BaseActorList baseActorList;
        BaseObjectList baseObjectList;
        BaseWorldstate baseWorldstate;

        std::unique_ptr<SystemPacketController> systemPacketController;
        std::unique_ptr<PlayerPacketController> playerPacketController;
        std::unique_ptr<ActorPacketController> actorPacketController;
        std::unique_ptr<ObjectPacketController> objectPacketController;
        std::unique_ptr<WorldstatePacketController> worldstatePacketController;

        bool running;
        int exitCode;
        PacketPreInit::PluginContainer samples;
    };
}


#endif //OPENMW_NETWORKING_HPP
