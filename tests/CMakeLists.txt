cmake_minimum_required(VERSION 3.8)
project(StrideParser_tests)

option(STRIDEPARSER_BUILD_TESTS "Build and run unit test for the Stride parser" OFF)

# Get and build googletest
if (NOT gtest)
    message("Building googletest with strideparser build")
    include(FetchContent)
    FetchContent_Declare(
    googletest
    GIT_REPOSITORY https://github.com/google/googletest.git
    GIT_TAG        release-1.12.0
    )
    set(gtest_force_shared_crt ON CACHE BOOL "" FORCE)
    FetchContent_MakeAvailable(googletest)
    # gtest is built as C++20 here, and newer clangs warn about its own headers
    # (-Wcharacter-conversion). Treat them as system headers, as the targets
    # that link gtest already do.
    target_include_directories(gtest SYSTEM PRIVATE
      "${googletest_SOURCE_DIR}/googletest/include")
endif()


set(TEST_SOURCES main.cpp
  basic.cpp
  block.cpp
  bundle.cpp
  function.cpp
  stream.cpp
  totext_test.cpp
  callable_syntax_tests.cpp
  stride_data_tests.cpp
  literal_tests.cpp
)


add_executable(strideparser_tests ${TEST_SOURCES})

set_target_properties(strideparser_tests PROPERTIES
  CXX_STANDARD 20
  CXX_STANDARD_REQUIRED ON
)

add_test(NAME strideparser_tests COMMAND strideparser_tests)

target_link_libraries(strideparser_tests PUBLIC StrideParser gtest)
target_compile_definitions(strideparser_tests PUBLIC
  "-DTESTS_SOURCE_DIR=\"${CMAKE_CURRENT_SOURCE_DIR}/data/\"")

if (STRIDEPARSER_CODE_COVERAGE)
  set_target_properties(strideparser_tests PROPERTIES COMPILE_FLAGS "-fPIE -g -O0 -Wall -fprofile-arcs -ftest-coverage")
  target_link_libraries(strideparser_tests PUBLIC gcov)
endif()
