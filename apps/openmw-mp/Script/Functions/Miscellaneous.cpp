#include "Miscellaneous.hpp"

#include <components/openmw-mp/TimedLog.hpp>

#include <apps/openmw-mp/Networking.hpp>

#include <extern/PicoSHA2/picosha2.h>

#include <iostream>
#include <random>

#include <sodium.h>
#include <stdexcept>

static std::string tempRandomString;
static std::string tempHashString;

const char* MiscellaneousFunctions::GenerateRandomString(unsigned int length)
{
    constexpr unsigned int maximumLength = 4096;
    if (length > maximumLength)
        throw std::invalid_argument("GenerateRandomString length exceeds 4096 characters");

    static constexpr char characters[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    constexpr std::uint32_t characterCount = sizeof(characters) - 1;

    std::string randomString(length, '\0');
    for (std::size_t i = 0; i < length; ++i)
        randomString[i] = characters[randombytes_uniform(characterCount)];

    tempRandomString = std::move(randomString);
    return tempRandomString.c_str();
}

const char* MiscellaneousFunctions::GetSHA256Hash(const char* inputString)
{
    tempHashString = picosha2::hash256_hex_string(std::string{inputString});
    return tempHashString.c_str();
}

unsigned int MiscellaneousFunctions::GetLastPlayerId()
{
    return Players::getLastPlayerId();
}

int MiscellaneousFunctions::GetCurrentMpNum()
{
    return mwmp::Networking::getPtr()->getCurrentMpNum();
}

void MiscellaneousFunctions::SetCurrentMpNum(int mpNum)
{
    mwmp::Networking::getPtr()->setCurrentMpNum(mpNum);
}
