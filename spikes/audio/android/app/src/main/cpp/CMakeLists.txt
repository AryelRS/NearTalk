# SPDX-License-Identifier: GPL-3.0-or-later
# F0.3 spike (ADR-0008): libopus + AAudio behind a small C API for dart:ffi.
cmake_minimum_required(VERSION 3.22)
project(ntaudio C)

include(FetchContent)
# Official release tarball pinned by the SHA-256 published in
# https://downloads.xiph.org/releases/opus/SHA256SUMS.txt and built from
# source: no prebuilt binaries (F-Droid friendly).
FetchContent_Declare(opus
  URL https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz
  URL_HASH SHA256=6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1)
set(OPUS_BUILD_SHARED_LIBRARY OFF CACHE BOOL "" FORCE)
set(OPUS_BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(OPUS_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_PKG_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_CMAKE_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(opus)

add_library(ntaudio SHARED ntaudio.c)
target_link_libraries(ntaudio PRIVATE opus aaudio log)
# Profile builds are debuggable variants (-O0); measure optimized code.
target_compile_options(opus PRIVATE -O2)
target_compile_options(ntaudio PRIVATE -O2 -Wall -Wextra)
