add_executable(mwnet-directory main.cpp)
target_link_libraries(mwnet-directory PRIVATE mwnet-directory-core)
# The desktop macOS bundles do not relocate the backend's Homebrew libraries.
# Keep this operator backend out of the experimental desktop package.
if(WIN32)
    install(TARGETS mwnet-directory RUNTIME DESTINATION ".")
elseif(NOT APPLE)
    if(DEFINED BINDIR AND NOT "${BINDIR}" STREQUAL "")
        install(TARGETS mwnet-directory RUNTIME DESTINATION "${BINDIR}")
    else()
        install(TARGETS mwnet-directory RUNTIME DESTINATION bin)
    endif()
endif()
