#include "AuthenticationRateLimiter.hpp"

#include <components/openmw-mp/Protocol/ProtocolLimits.hpp>

#include <algorithm>
#include <array>
#include <cctype>
#include <charconv>
#include <cstdint>
#include <functional>
#include <iomanip>
#include <sstream>

namespace mwmp::security
{
    namespace
    {
        bool parseIpv4Octets(std::string_view text, std::array<std::uint8_t, 4>& out) noexcept
        {
            std::size_t start = 0;
            for (std::size_t index = 0; index < 4; ++index)
            {
                const auto dot = index < 3 ? text.find('.', start) : std::string_view::npos;
                if ((index < 3 && dot == std::string_view::npos)
                    || (index == 3 && text.find('.', start) != std::string_view::npos))
                    return false;
                const auto part = text.substr(start, dot == std::string_view::npos ? text.size() - start : dot - start);
                if (part.empty() || (part.size() > 1 && part.front() == '0'))
                    return false;
                unsigned int value = 0;
                const auto [ptr, ec] = std::from_chars(part.data(), part.data() + part.size(), value, 10);
                if (ec != std::errc{} || ptr != part.data() + part.size() || value > 255)
                    return false;
                out[index] = static_cast<std::uint8_t>(value);
                start = dot + 1;
            }
            return true;
        }

        bool parseIpv6Hextets(std::string_view text, std::array<std::uint16_t, 8>& out) noexcept
        {
            if (text.empty())
                return false;
            if (const auto zone = text.find('%'); zone != std::string_view::npos)
                text = text.substr(0, zone);
            const auto doubleColon = text.find("::");
            if (doubleColon != std::string_view::npos && text.find("::", doubleColon + 2) != std::string_view::npos)
                return false;

            auto parseSide = [](std::string_view side, std::array<std::uint16_t, 8>& words, std::size_t& count,
                                 bool allowTrailingIpv4) noexcept {
                count = 0;
                if (side.empty())
                    return true;
                std::size_t pos = 0;
                while (pos <= side.size())
                {
                    if (count >= 8)
                        return false;
                    const auto colon = side.find(':', pos);
                    const auto token = side.substr(pos, colon == std::string_view::npos ? side.size() - pos : colon - pos);
                    if (token.empty())
                        return false;
                    if (allowTrailingIpv4 && colon == std::string_view::npos && token.find('.') != std::string_view::npos)
                    {
                        std::array<std::uint8_t, 4> v4{};
                        if (count > 6 || !parseIpv4Octets(token, v4))
                            return false;
                        words[count++] = static_cast<std::uint16_t>((v4[0] << 8U) | v4[1]);
                        words[count++] = static_cast<std::uint16_t>((v4[2] << 8U) | v4[3]);
                        return true;
                    }
                    if (token.size() > 4)
                        return false;
                    unsigned int value = 0;
                    const auto [ptr, ec] = std::from_chars(token.data(), token.data() + token.size(), value, 16);
                    if (ec != std::errc{} || ptr != token.data() + token.size() || value > 0xffffU)
                        return false;
                    words[count++] = static_cast<std::uint16_t>(value);
                    if (colon == std::string_view::npos)
                        break;
                    pos = colon + 1;
                }
                return true;
            };

            std::array<std::uint16_t, 8> head{};
            std::array<std::uint16_t, 8> tail{};
            std::size_t headCount = 0;
            std::size_t tailCount = 0;
            if (doubleColon == std::string_view::npos)
            {
                if (!parseSide(text, head, headCount, true) || headCount != 8)
                    return false;
                out = head;
                return true;
            }
            if (!parseSide(text.substr(0, doubleColon), head, headCount, false)
                || !parseSide(text.substr(doubleColon + 2), tail, tailCount, true)
                || headCount + tailCount >= 8)
                return false;
            out.fill(0);
            for (std::size_t index = 0; index < headCount; ++index)
                out[index] = head[index];
            for (std::size_t index = 0; index < tailCount; ++index)
                out[8 - tailCount + index] = tail[index];
            return true;
        }

        std::string canonicalRateAddress(std::string_view raw)
        {
            std::string_view candidate = raw;
            if (!candidate.empty() && candidate.front() == '[')
            {
                if (const auto close = candidate.find(']'); close != std::string_view::npos)
                    candidate = candidate.substr(1, close - 1);
            }
            else if (std::ranges::count(candidate, ':') == 1)
            {
                candidate = candidate.substr(0, candidate.find(':'));
            }

            std::array<std::uint8_t, 4> v4{};
            if (parseIpv4Octets(candidate, v4))
            {
                return std::to_string(v4[0]) + '.' + std::to_string(v4[1]) + '.'
                    + std::to_string(v4[2]) + '.' + std::to_string(v4[3]);
            }

            std::array<std::uint16_t, 8> v6{};
            if (parseIpv6Hextets(candidate, v6))
            {
                if (v6[0] == 0 && v6[1] == 0 && v6[2] == 0 && v6[3] == 0 && v6[4] == 0 && v6[5] == 0xffffU)
                {
                    return std::to_string(v6[6] >> 8U) + '.' + std::to_string(v6[6] & 0xffU) + '.'
                        + std::to_string(v6[7] >> 8U) + '.' + std::to_string(v6[7] & 0xffU);
                }
                std::ostringstream out;
                out << std::hex << v6[0] << ':' << v6[1] << ':' << v6[2] << ':' << v6[3] << "::/64";
                return out.str();
            }
            return std::string(raw);
        }
    }

    AuthenticationRateLimiter::AuthenticationRateLimiter(AuthenticationLimits limits)
        : mLimits(limits)
    {
    }

    std::size_t AuthenticationRateLimiter::AccountAddressHash::operator()(
        const AccountAddress& value) const noexcept
    {
        const std::size_t account = std::hash<std::string>{}(value.account);
        const std::size_t address = std::hash<std::string>{}(value.address);
        return account ^ (address + 0x9e3779b9U + (account << 6U) + (account >> 2U));
    }

    bool AuthenticationRateLimiter::validIdentity(
        std::string_view account, std::string_view address) noexcept
    {
        return !account.empty() && account.size() <= protocol::limits::accountNameBytes
            && !address.empty() && address.size() <= 128;
    }

    AuthenticationRateLimiter::AccountAddress AuthenticationRateLimiter::key(
        std::string_view account, std::string_view address)
    {
        AccountAddress result;
        result.account.reserve(account.size());
        for (const unsigned char character : account)
            result.account.push_back(static_cast<char>(std::tolower(character)));
        result.address = canonicalRateAddress(address);
        return result;
    }

    void AuthenticationRateLimiter::prune(Clock::time_point now)
    {
        const auto retention = mLimits.failureWindow + mLimits.lockoutDuration;
        std::erase_if(mFailures, [&](const auto& entry) {
            if (entry.second.lockedUntil > now)
                return false;
            if (entry.second.failures.empty() && now - entry.second.lastSeen > mLimits.failureWindow)
                return true;
            return now - entry.second.lastSeen > retention;
        });
        std::erase_if(mAddresses, [&](const auto& entry) {
            return now - entry.second.lastSeen > retention;
        });
    }

    AuthenticationAttemptDecision AuthenticationRateLimiter::begin(
        std::string_view account, std::string_view address, Clock::time_point now)
    {
        if (!validIdentity(account, address) || mLimits.failuresBeforeLockout == 0
            || mLimits.preKdfAttemptsPerMinute <= 0.0 || mLimits.preKdfBurst < 1.0
            || mLimits.maximumTrackedEntries == 0)
            return AuthenticationAttemptDecision::InvalidIdentity;

        std::scoped_lock lock(mMutex);
        prune(now);
        const AccountAddress accountAddress = key(account, address);
        auto failure = mFailures.find(accountAddress);
        if (failure == mFailures.end() && mFailures.size() >= mLimits.maximumTrackedEntries)
            return AuthenticationAttemptDecision::CapacityReached;
        if (failure != mFailures.end())
        {
            failure->second.lastSeen = now;
            if (failure->second.lockedUntil > now)
                return AuthenticationAttemptDecision::AccountAndAddressLocked;
        }

        auto addressState = mAddresses.find(accountAddress.address);
        if (addressState == mAddresses.end())
        {
            if (mAddresses.size() >= mLimits.maximumTrackedEntries)
                return AuthenticationAttemptDecision::CapacityReached;
            AddressState initial;
            initial.tokens = mLimits.preKdfBurst;
            initial.lastRefill = now;
            initial.lastSeen = now;
            addressState = mAddresses.emplace(accountAddress.address, initial).first;
        }

        AddressState& state = addressState->second;
        const double elapsedMinutes = std::chrono::duration<double, std::ratio<60>>(
            now - state.lastRefill).count();
        state.tokens = std::min(mLimits.preKdfBurst,
            state.tokens + elapsedMinutes * mLimits.preKdfAttemptsPerMinute);
        state.lastRefill = now;
        state.lastSeen = now;
        if (state.tokens < 1.0)
            return AuthenticationAttemptDecision::PreKdfRateLimited;
        // A throttled request must not reserve shared account-tracking capacity.
        if (failure == mFailures.end())
            failure = mFailures.emplace(accountAddress, FailureState{}).first;
        failure->second.lastSeen = now;
        state.tokens -= 1.0;
        return AuthenticationAttemptDecision::Allowed;
    }

    void AuthenticationRateLimiter::recordFailure(
        std::string_view account, std::string_view address, Clock::time_point now)
    {
        if (!validIdentity(account, address))
            return;
        std::scoped_lock lock(mMutex);
        const auto found = mFailures.find(key(account, address));
        if (found == mFailures.end())
            return;

        FailureState& state = found->second;
        state.lastSeen = now;
        while (!state.failures.empty() && now - state.failures.front() > mLimits.failureWindow)
            state.failures.pop_front();
        state.failures.push_back(now);
        if (state.failures.size() >= mLimits.failuresBeforeLockout)
        {
            state.failures.clear();
            state.lockedUntil = now + mLimits.lockoutDuration;
        }
    }

    void AuthenticationRateLimiter::recordSuccess(
        std::string_view account, std::string_view address)
    {
        if (!validIdentity(account, address))
            return;
        std::scoped_lock lock(mMutex);
        mFailures.erase(key(account, address));
    }

    std::size_t AuthenticationRateLimiter::trackedAccountAddresses() const
    {
        std::scoped_lock lock(mMutex);
        return mFailures.size();
    }

    std::size_t AuthenticationRateLimiter::trackedAddresses() const
    {
        std::scoped_lock lock(mMutex);
        return mAddresses.size();
    }
}
