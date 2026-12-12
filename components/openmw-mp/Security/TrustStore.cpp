#include "TrustStore.hpp"

#include "SodiumInit.hpp"

#include <components/openmw-mp/Persistence/AtomicFile.hpp>

#include <boost/property_tree/json_parser.hpp>
#include <boost/property_tree/ptree.hpp>

#include <algorithm>
#include <array>
#include <cctype>
#include <charconv>
#include <fstream>
#include <span>
#include <sstream>
#include <system_error>

#include <sodium.h>

namespace mwmp::security
{
    namespace
    {
        constexpr std::uint32_t sSchemaVersion = 1;
        constexpr std::uintmax_t sMaximumTrustStoreBytes = 1024U * 1024U;
        constexpr std::size_t sMaximumTrustedServers = 4096;
        constexpr std::string_view sFingerprintPrefix = "ed25519/";

        bool parseIpv4Literal(std::string_view text, std::array<std::uint8_t, 4>& out) noexcept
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

        std::optional<std::string> canonicalizeIpv6Literal(std::string_view text)
        {
            std::string_view zone;
            if (const auto pct = text.find('%'); pct != std::string_view::npos)
            {
                zone = text.substr(pct + 1);
                text = text.substr(0, pct);
                if (zone.empty())
                    return std::nullopt;
                for (const unsigned char ch : zone)
                    if (!(std::isalnum(ch) || ch == '-' || ch == '_' || ch == '.'))
                        return std::nullopt;
            }
            if (text.empty())
                return std::nullopt;
            const auto doubleColon = text.find("::");
            if (doubleColon != std::string_view::npos && text.find("::", doubleColon + 2) != std::string_view::npos)
                return std::nullopt;

            auto parseSide = [](std::string_view side, std::array<std::uint16_t, 8>& words, std::size_t& count,
                                 bool allowIpv4) noexcept {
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
                    if (allowIpv4 && colon == std::string_view::npos && token.find('.') != std::string_view::npos)
                    {
                        std::array<std::uint8_t, 4> v4{};
                        if (count > 6 || !parseIpv4Literal(token, v4))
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

            std::array<std::uint16_t, 8> words{};
            std::array<std::uint16_t, 8> head{};
            std::array<std::uint16_t, 8> tail{};
            std::size_t headCount = 0;
            std::size_t tailCount = 0;
            if (doubleColon == std::string_view::npos)
            {
                if (!parseSide(text, head, headCount, true) || headCount != 8)
                    return std::nullopt;
                words = head;
            }
            else
            {
                if (!parseSide(text.substr(0, doubleColon), head, headCount, false)
                    || !parseSide(text.substr(doubleColon + 2), tail, tailCount, true)
                    || headCount + tailCount >= 8)
                    return std::nullopt;
                for (std::size_t index = 0; index < headCount; ++index)
                    words[index] = head[index];
                for (std::size_t index = 0; index < tailCount; ++index)
                    words[8 - tailCount + index] = tail[index];
            }

            std::size_t bestStart = 8;
            std::size_t bestLen = 0;
            for (std::size_t index = 0; index < 8;)
            {
                if (words[index] != 0)
                {
                    ++index;
                    continue;
                }
                std::size_t len = 0;
                while (index + len < 8 && words[index + len] == 0)
                    ++len;
                if (len > 1 && len > bestLen)
                {
                    bestStart = index;
                    bestLen = len;
                }
                index += len;
            }

            std::ostringstream out;
            out << std::hex;
            for (std::size_t index = 0; index < 8;)
            {
                if (index == bestStart)
                {
                    out << "::";
                    index += bestLen;
                    continue;
                }
                if (index > 0 && index != bestStart + bestLen)
                    out << ':';
                out << words[index++];
            }
            if (!zone.empty())
            {
                out << '%';
                for (const unsigned char ch : zone)
                    out << static_cast<char>(std::tolower(ch));
            }
            return out.str();
        }
    }

    TrustStore::TrustStore(std::filesystem::path path) noexcept
        : mPath(std::move(path))
    {
    }

    TrustStore::TrustStore(TrustStore&& other) noexcept
    {
        std::scoped_lock lock(other.mMutex);
        mPath = std::move(other.mPath);
        mServers = std::move(other.mServers);
    }

    TrustStore& TrustStore::operator=(TrustStore&& other) noexcept
    {
        if (this != &other)
        {
            std::scoped_lock lock(mMutex, other.mMutex);
            mPath = std::move(other.mPath);
            mServers = std::move(other.mServers);
        }
        return *this;
    }

    std::optional<TrustStore> TrustStore::load(const std::filesystem::path& path, std::string& error)
    {
        error.clear();
        if (!initializeSodium(&error))
            return std::nullopt;
        TrustStore store(path);
        std::error_code filesystemError;
        if (!std::filesystem::exists(path, filesystemError))
        {
            if (filesystemError)
            {
                error = "failed to inspect the trust store: " + filesystemError.message();
                return std::nullopt;
            }
            return store;
        }
        if (std::filesystem::file_size(path, filesystemError) > sMaximumTrustStoreBytes
            || filesystemError)
        {
            error = filesystemError ? "failed to inspect the trust store: " + filesystemError.message()
                                    : "trust store exceeds the 1 MiB limit";
            return std::nullopt;
        }

        try
        {
            boost::property_tree::ptree root;
            boost::property_tree::read_json(path.string(), root);
            if (root.get<std::uint32_t>("schemaVersion") != sSchemaVersion)
            {
                error = "unsupported trust store schema version";
                return std::nullopt;
            }
            const auto& servers = root.get_child("servers");
            for (const auto& [endpoint, value] : servers)
            {
                const std::string storedFingerprint = value.get_value<std::string>();
                if (endpoint.empty() || !isValidFingerprint(storedFingerprint)
                    || !store.mServers.emplace(endpoint, storedFingerprint).second
                    || store.mServers.size() > sMaximumTrustedServers)
                {
                    error = "trust store contains an invalid or duplicate server entry";
                    return std::nullopt;
                }
            }
            return store;
        }
        catch (const std::exception& exception)
        {
            error = "failed to parse the trust store: " + std::string(exception.what());
            return std::nullopt;
        }
    }

    TrustDecision TrustStore::assess(std::string_view host, std::uint16_t port,
        std::string_view presentedFingerprint) const
    {
        const auto endpoint = canonicalEndpoint(host, port);
        if (!endpoint)
            return TrustDecision::InvalidEndpoint;
        if (!isValidFingerprint(presentedFingerprint))
            return TrustDecision::InvalidFingerprint;

        std::scoped_lock lock(mMutex);
        const auto found = mServers.find(*endpoint);
        if (found == mServers.end())
            return TrustDecision::ConfirmationRequired;
        return found->second == presentedFingerprint ? TrustDecision::Trusted
                                                     : TrustDecision::FingerprintMismatch;
    }

    bool TrustStore::trust(std::string_view host, std::uint16_t port,
        std::string_view fingerprintValue, std::string& error)
    {
        const auto endpoint = canonicalEndpoint(host, port);
        if (!endpoint || !isValidFingerprint(fingerprintValue))
        {
            error = "invalid server endpoint or Ed25519 fingerprint";
            return false;
        }

        std::scoped_lock lock(mMutex);
        const auto found = mServers.find(*endpoint);
        if (found != mServers.end() && found->second != fingerprintValue)
        {
            error = "the server fingerprint does not match the existing trust record";
            return false;
        }
        if (found != mServers.end())
            return true;
        if (mServers.size() >= sMaximumTrustedServers)
        {
            error = "trust store has reached its server limit";
            return false;
        }

        mServers.emplace(*endpoint, fingerprintValue);
        if (!save(error))
        {
            mServers.erase(*endpoint);
            return false;
        }
        return true;
    }

    std::optional<std::string> TrustStore::trustedFingerprint(
        std::string_view host, std::uint16_t port) const
    {
        const auto endpoint = canonicalEndpoint(host, port);
        if (!endpoint)
            return std::nullopt;
        std::scoped_lock lock(mMutex);
        const auto found = mServers.find(*endpoint);
        return found == mServers.end() ? std::nullopt : std::optional(found->second);
    }

    std::optional<std::string> TrustStore::canonicalEndpoint(std::string_view host, std::uint16_t port)
    {
        if (host.empty() || host.size() > 253 || port == 0)
            return std::nullopt;
        if (host.front() == '[' && host.back() == ']' && host.size() > 2)
            host = host.substr(1, host.size() - 2);
        while (host.size() > 1 && host.back() == '.')
            host.remove_suffix(1);

        if (host.find(':') != std::string_view::npos)
        {
            const auto normalizedIpv6 = canonicalizeIpv6Literal(host);
            if (!normalizedIpv6)
                return std::nullopt;
            return '[' + *normalizedIpv6 + "]:" + std::to_string(port);
        }

        std::string canonical;
        canonical.reserve(host.size() + 8);
        for (const unsigned char character : host)
        {
            if (!(std::isalnum(character) || character == '.' || character == '-' || character == '_'))
                return std::nullopt;
            canonical.push_back(static_cast<char>(std::tolower(character)));
        }
        if (canonical.empty())
            return std::nullopt;
        canonical += ':' + std::to_string(port);
        return canonical;
    }

    bool TrustStore::isValidFingerprint(std::string_view value) noexcept
    {
        if (!initializeSodium())
            return false;
        if (!value.starts_with(sFingerprintPrefix))
            return false;
        value.remove_prefix(sFingerprintPrefix.size());
        std::array<unsigned char, crypto_sign_PUBLICKEYBYTES> decoded{};
        std::size_t decodedBytes = 0;
        return sodium_base642bin(decoded.data(), decoded.size(), value.data(), value.size(), nullptr,
                   &decodedBytes, nullptr, sodium_base64_VARIANT_URLSAFE_NO_PADDING)
                == 0
            && decodedBytes == decoded.size();
    }

    bool TrustStore::save(std::string& error) const
    {
        if (mPath.empty())
            return true;
        try
        {
            boost::property_tree::ptree root;
            boost::property_tree::ptree servers;
            root.put("schemaVersion", sSchemaVersion);
            for (const auto& [endpoint, fingerprintValue] : mServers)
            {
                boost::property_tree::ptree value;
                value.put_value(fingerprintValue);
                servers.push_back({ endpoint, value });
            }
            root.add_child("servers", servers);

            std::ostringstream serialized;
            boost::property_tree::write_json(serialized, root, false);
            const std::string payload = serialized.str();
            persistence::AtomicWriteOptions writeOptions;
            writeOptions.backup = persistence::BackupPolicy::None;
            writeOptions.ownerOnly = true;
            writeOptions.maximumBytes = sMaximumTrustStoreBytes;
            std::string writeError;
            if (!persistence::writeFileAtomically(
                    mPath, std::as_bytes(std::span(payload)), writeOptions, writeError))
            {
                error = "failed to atomically write the trust store: " + writeError;
                return false;
            }
            return true;
        }
        catch (const std::exception& exception)
        {
            error = "failed to save the trust store: " + std::string(exception.what());
            return false;
        }
    }
}
