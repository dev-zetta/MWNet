#include <iostream>
#include <stdexcept>
#include "LangLua.hpp"
#include <Script/API/TimerAPI.hpp>
#include <Script/API/PublicFnAPI.hpp>

namespace
{
    const char* requireLuaString(lua_State* lua, int index)
    {
        if (!lua_isstring(lua, index))
            throw std::invalid_argument("Lua: expected string argument");
        const char* value = sol::stack::get<const char*>(lua, index);
        if (value == nullptr)
            throw std::invalid_argument("Lua: expected non-null string argument");
        return value;
    }
}

inline std::vector<boost::any> DefToVec(lua_State *lua, std::string types, int args_begin, int args_n)
{
    std::vector<boost::any> args;

    for (int i = args_begin; i < args_n + args_begin; i++)
    {
        switch (types[i - args_begin])
        {
            case 'i':
            {
                args.emplace_back(sol::stack::get<unsigned int>(lua, i));
                break;
            }

            case 'q':
            {
                args.emplace_back(sol::stack::get<signed int>(lua, i));
                break;
            }

            case 'f':
            {
                args.emplace_back(sol::stack::get<double>(lua, i));
                break;
            }

            case 's':
            {
                args.emplace_back(std::string(requireLuaString(lua, i)));
                break;
            }

            default:
            {
                std::stringstream ssErr;
                ssErr << "Lua: Unknown argument identifier \"" << types[i - args_begin] << "\"" << std::endl;
                throw std::runtime_error(ssErr.str());
            }
        }
    }
    return args;
}

int LangLua::MakePublic(lua_State *lua)
{
    const char * callback = requireLuaString(lua, 1);
    const char * name = requireLuaString(lua, 2);
    char ret_type = sol::stack::get<char>(lua, 3);
    const char * def = requireLuaString(lua, 4);

    Public::MakePublic(callback, lua, name, ret_type, def);
    return 0;

}

int LangLua::CallPublic(lua_State *lua)
{
    const char * name = requireLuaString(lua, 1);

    int args_n = lua_gettop(lua) - 1;

    std::string types = Public::GetDefinition(name);

    if (args_n != static_cast<long>(types.size()))
        throw std::invalid_argument("Script call: Number of arguments does not match definition");

    std::vector<boost::any> args = DefToVec(lua, types, 2, args_n);

    boost::any result = Public::Call(&name[0], args);
    if (result.empty())
        return 0;

    if (result.type() == typeid(signed int))
        sol::stack::push(lua, boost::any_cast<signed int>(result));
    else if (result.type() == typeid(unsigned int))
        sol::stack::push(lua, boost::any_cast<unsigned int>(result));
    else if (result.type() == typeid(double))
        sol::stack::push(lua, boost::any_cast<double>(result));
    else if (result.type() == typeid(bool))
        sol::stack::push(lua, boost::any_cast<bool>(result));
    else if (result.type() == typeid(std::string))
        sol::stack::push(lua, boost::any_cast<const std::string&>(result));
    else if (result.type() == typeid(const char*))
        sol::stack::push(lua, boost::any_cast<const char*>(result));
    else
        return 0;
    return 1;
}

int LangLua::CreateTimer(lua_State *lua)
{
    const char * callback = requireLuaString(lua, 1);
    int msec = sol::stack::get<int>(lua, 2);

    int id = mwmp::TimerAPI::CreateTimerLua(lua, callback, msec, "", std::vector<boost::any>());
    sol::stack::push(lua, id);
    return 1;
}

int LangLua::CreateTimerEx(lua_State *lua)
{
    const char * callback = requireLuaString(lua, 1);
    int msec = sol::stack::get<int>(lua, 2);
    const char * types = requireLuaString(lua, 3);

    int args_n = static_cast<int>(lua_strlen(lua, 3));
    if (lua_gettop(lua) - 3 < args_n)
        throw std::invalid_argument("CreateTimerEx: fewer arguments supplied than declared in type string");

    std::vector<boost::any> args = DefToVec(lua, types, 4, args_n);

    int id = mwmp::TimerAPI::CreateTimerLua(lua, callback, msec, types, std::move(args));
    sol::stack::push(lua, id);
    return 1;
}
