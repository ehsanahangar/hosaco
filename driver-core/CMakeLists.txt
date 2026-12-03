cmake_minimum_required(VERSION 3.16)
project(HOSACO_HC630_DriverCore LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(HosacoProtocol
    src/HosacoProtocol.cpp
    src/XpsGeometry.cpp
    src/XpsFontResources.cpp
    src/XpsJobConverter.cpp
)
target_include_directories(HosacoProtocol PUBLIC src)

if(MSVC)
    target_compile_options(HosacoProtocol PRIVATE /W4 /permissive-)
else()
    target_compile_options(HosacoProtocol PRIVATE -Wall -Wextra -Wpedantic)
endif()

if(WIN32)
    target_sources(HosacoProtocol PRIVATE src/Win32SerialTransport.cpp)
    add_executable(HosacoSquareTest tests/WindowsSquareSender.cpp)
    target_link_libraries(HosacoSquareTest PRIVATE HosacoProtocol)
endif()

add_executable(ProtocolTests tests/ProtocolTests.cpp)
target_link_libraries(ProtocolTests PRIVATE HosacoProtocol)

add_executable(XpsGeometryTests tests/XpsGeometryTests.cpp)
target_link_libraries(XpsGeometryTests PRIVATE HosacoProtocol)

enable_testing()
add_test(NAME ProtocolTests COMMAND ProtocolTests)
add_test(NAME XpsGeometryTests COMMAND XpsGeometryTests)
