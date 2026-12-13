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

    // Long curves must not be serialized as a single oversized HP-GL PD command.
    // Splitting with another PD (not PU) must preserve one continuous pen-down path.
    hosaco::JobBuilder longCurve(40.0, hosaco::OriginMode::CurrentHeadRelative);
    longCurve.begin();
    longCurve.moveTo({0.0, 0.0});
    constexpr int kLongCurvePoints = 64;
    for (int i = 1; i <= kLongCurvePoints; ++i) {
        longCurve.lineTo({static_cast<double>(i), static_cast<double>(i) * 0.5});
    }
    longCurve.end();

    std::size_t pdCommands = 0;
    std::size_t pdPairs = 0;
    std::int64_t finalX = 0;
    std::int64_t finalY = 0;
    bool sawPenDown = false;
    bool penUpAfterPenDown = false;
    std::size_t offset = 0;
    const std::string& longCommand = longCurve.command();
    while (offset < longCommand.size()) {
        const auto end = longCommand.find(';', offset);
        const std::string token = longCommand.substr(
            offset, end == std::string::npos ? std::string::npos : end - offset);
        if (token.rfind("PD", 0) == 0) {
            if (token.size() > 80) {
                std::cerr << "Oversized HP-GL PD command was not chunked: " << token.size() << " bytes.\\n";
                return 1;
            }
            ++pdCommands;
            sawPenDown = true;
            std::size_t pairStart = 2;
            while (pairStart < token.size()) {
                const auto comma = token.find(',', pairStart);
                const auto nextComma = token.find(',', comma == std::string::npos ? token.size() : comma + 1);
                if (comma == std::string::npos || nextComma == std::string::npos) {
                    std::cerr << "Malformed coordinate pair in chunked PD command.\\n";
                    return 1;
                }
                try {
                    finalX += std::stoll(token.substr(pairStart, comma - pairStart));
                    finalY += std::stoll(token.substr(comma + 1, nextComma - comma - 1));
                } catch (...) {
                    std::cerr << "Invalid coordinate in chunked PD command.\\n";
                    return 1;
                }
                ++pdPairs;
                pairStart = nextComma + 1;
            }
        } else if (token.rfind("PU", 0) == 0 && sawPenDown) {
            penUpAfterPenDown = true;
        }
        if (end == std::string::npos) break;
        offset = end + 1;
    }
    if (pdCommands < 2 || pdPairs != kLongCurvePoints ||
        finalX != 2560 || finalY != 1280 || penUpAfterPenDown) {
        std::cerr << "Long HP-GL polyline chunking regression FAILED; commands="
                  << pdCommands << "; pairs=" << pdPairs
                  << "; endpoint=" << finalX << "," << finalY
                  << "; penUpBetweenChunks=" << (penUpAfterPenDown ? "yes" : "no") << "\\n";
        return 1;
    }
    std::cout << "PASS: long 64-point curve is split into bounded PD commands without lifting the pen or losing coordinates.\\n";

    return 0;
}
