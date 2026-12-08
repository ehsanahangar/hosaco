cmake_minimum_required(VERSION 3.16)
project(HOSACO_HC630_DriverCore LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(HosacoProtocol
    src/HosacoProtocol.cpp
    src/HosacoPdlDecoder.cpp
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
    target_sources(HosacoProtocol PRIVATE
        src/Win32SerialTransport.cpp
        src/XpsDirectWriteFont.cpp
        src/XpsGlyphRenderer.cpp
    )
    target_link_libraries(HosacoProtocol PUBLIC dwrite)

    add_executable(HosacoSquareTest tests/WindowsSquareSender.cpp)
    target_link_libraries(HosacoSquareTest PRIVATE HosacoProtocol)

    add_executable(XpsDirectWriteFontTests tests/XpsDirectWriteFontTests.cpp)
    target_link_libraries(XpsDirectWriteFontTests PRIVATE HosacoProtocol)
endif()

add_executable(ProtocolTests tests/ProtocolTests.cpp)
target_link_libraries(ProtocolTests PRIVATE HosacoProtocol)

add_executable(PdlDecoderTests tests/PdlDecoderTests.cpp)
target_link_libraries(PdlDecoderTests PRIVATE HosacoProtocol)

add_executable(XpsGeometryTests tests/XpsGeometryTests.cpp)
target_link_libraries(XpsGeometryTests PRIVATE HosacoProtocol)

add_executable(MediaPipelineTests tests/MediaPipelineTests.cpp)
target_link_libraries(MediaPipelineTests PRIVATE HosacoProtocol)

enable_testing()
add_test(NAME ProtocolTests COMMAND ProtocolTests)
add_test(NAME PdlDecoderTests COMMAND PdlDecoderTests)
add_test(NAME XpsGeometryTests COMMAND XpsGeometryTests)
add_test(NAME MediaPipelineTests COMMAND MediaPipelineTests)
if(WIN32)
    add_test(
        NAME XpsDirectWriteFontTests
        COMMAND XpsDirectWriteFontTests "$ENV{WINDIR}/Fonts/arial.ttf"
    )
endif()
