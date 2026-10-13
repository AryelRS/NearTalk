# SPDX-License-Identifier: GPL-3.0-or-later
# NearTalk audio engine (ADR-0008): libopus 1.6.1 + AAudio for dart:ffi.
cmake_minimum_required(VERSION 3.22)
project(ntaudio C)

include(FetchContent)

# Check local cache first, fallback to official URLs
set(OPUS_LOCAL "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../../.cache/neartalk-opus/opus-1.6.1.tar.gz")
if(EXISTS "${OPUS_LOCAL}")
  FetchContent_Declare(opus
    URL "${OPUS_LOCAL}"
    URL_HASH SHA256=6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1)
else()
  FetchContent_Declare(opus
    URL https://ftp.osuosl.org/pub/xiph/releases/opus/opus-1.6.1.tar.gz
        https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz
    URL_HASH SHA256=6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1)
endif()

set(OPUS_BUILD_SHARED_LIBRARY OFF CACHE BOOL "" FORCE)
set(OPUS_BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(OPUS_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_PKG_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_CMAKE_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(opus)

add_library(ntaudio SHARED ntaudio.c)
target_link_libraries(ntaudio PRIVATE opus aaudio log)

target_compile_options(opus PRIVATE -O2)
target_compile_options(ntaudio PRIVATE -O2 -Wall -Wextra)
