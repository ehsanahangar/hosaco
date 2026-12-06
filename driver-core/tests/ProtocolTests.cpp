#include "HosacoProtocol.hpp"
#include <iostream>
#include <stdexcept>

int main() {
    const std::string expected = "\r\n;IN;PA0,0;PU1000,1000;PD2600,1000,2600,2600,1000,2600,1000,1000;PU0,0;!PG;";
    const auto actual = hosaco::makeSquareTest();
    if (actual != expected) {
        std::cerr << "Protocol regression test FAILED\nExpected: " << expected << "\nActual:   " << actual << "\n";
        return 1;
    }
    std::cout << "PASS: generated command exactly matches the square command verified on HC-630.\n";
    std::cout << actual << "\n";
    hosaco::JobBuilder relative(40.0, hosaco::OriginMode::CurrentHeadRelative);
    relative.begin();
    relative.moveTo({0.0, 0.0});
    relative.lineTo({40.0, 0.0});
    relative.lineTo({40.0, 40.0});
    relative.lineTo({0.0, 40.0});
    relative.lineTo({0.0, 0.0});
    relative.end();
    const std::string expectedRelative =
        "\r\n;PR;PU;PU0,0;PD1600,0,0,1600,-1600,0,0,-1600;PU;!PG;";
    if (relative.command() != expectedRelative) {
        std::cerr << "Current-head relative-origin regression FAILED\nExpected: "
                  << expectedRelative << "\nActual:   " << relative.command() << "\n";
        return 1;
    }
    if (relative.command().find(";IN;") != std::string::npos ||
        relative.command().find(";PU0,0;!PG") != std::string::npos) {
        std::cerr << "Relative-origin output must not initialize/home or return to absolute zero.\n";
        return 1;
    }
    std::cout << "PASS: current-head relative-origin output has no absolute home or return.\n";
    std::cout << relative.command() << "\n";

    // The user's reported 50 cm width must be one X-axis draw, with no
    // absolute home, no Y-axis drift, and no duplicate second pass.
    hosaco::JobBuilder widthTest(40.0, hosaco::OriginMode::CurrentHeadRelative);
    widthTest.begin();
    widthTest.moveTo({0.0, 0.0});
    widthTest.lineTo({500.0, 0.0});
    widthTest.end();
    const std::string expectedWidth = "\r\n;PR;PU;PU0,0;PD20000,0;PU;!PG;";
    if (widthTest.command() != expectedWidth ||
        widthTest.command().find(";IN;") != std::string::npos ||
        widthTest.command().find(";PU0,0;!PG;") != std::string::npos) {
        std::cerr << "500 mm X-axis current-head regression FAILED\\nExpected: "
                  << expectedWidth << "\\nActual:   " << widthTest.command() << "\\n";
        return 1;
    }
    std::cout << "PASS: 500 mm width is emitted as exactly one X-axis pen-down segment from the current head.\\n";
    std::cout << widthTest.command() << "\\n";
    return 0;
}
