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

    // Regression from the user's actual 959-byte FreeHand job: its circle
    // arrived as one 441-character PD command containing these 64 relative
    // segments. Keep the exact geometry but split the HP-GL parameter list into
    // short PD commands without lifting the pen between chunks.
    constexpr int freeHandCircleDeltas[][2] = {
        {-4, -70}, {-11, -68}, {-19, -66}, {-25, -63},
        {-32, -60}, {-37, -57}, {-44, -53}, {-48, -49},
        {-54, -44}, {-57, -39}, {-62, -35}, {-66, -29},
        {-69, -23}, {-72, -17}, {-75, -10}, {-77, -4},
        {-77, 4}, {-74, 10}, {-72, 17}, {-69, 23},
        {-66, 29}, {-62, 35}, {-58, 39}, {-53, 44},
        {-49, 49}, {-43, 53}, {-38, 57}, {-32, 60},
        {-25, 63}, {-18, 66}, {-12, 68}, {-4, 70},
        {4, 70}, {12, 68}, {18, 66}, {25, 63},
        {32, 60}, {38, 57}, {43, 53}, {49, 48},
        {53, 45}, {58, 39}, {62, 35}, {66, 29},
        {69, 23}, {72, 17}, {74, 10}, {77, 4},
        {77, -4}, {75, -10}, {72, -17}, {69, -23},
        {66, -29}, {62, -35}, {57, -39}, {54, -45},
        {48, -48}, {44, -53}, {37, -57}, {32, -60},
        {25, -63}, {19, -66}, {11, -68}, {4, -70}
    };
    constexpr std::size_t kLongCurvePoints =
        sizeof(freeHandCircleDeltas) / sizeof(freeHandCircleDeltas[0]);
    hosaco::JobBuilder longCurve(40.0, hosaco::OriginMode::CurrentHeadRelative);
    longCurve.begin();
    std::int64_t circleX = 4000;
    std::int64_t circleY = 4000;
    longCurve.moveTo({circleX / 40.0, circleY / 40.0});
    for (const auto& delta : freeHandCircleDeltas) {
        circleX += delta[0];
        circleY += delta[1];
        longCurve.lineTo({circleX / 40.0, circleY / 40.0});
    }
    longCurve.end();

    std::size_t pdCommands = 0;
    std::size_t pdPairs = 0;
    std::int64_t finalX = 0;
    std::int64_t finalY = 0;
    std::vector<std::string> tokens;
    std::size_t offset = 0;
    const std::string& longCommand = longCurve.command();
    while (offset < longCommand.size()) {
        const auto endToken = longCommand.find(';', offset);
        tokens.push_back(longCommand.substr(
            offset, endToken == std::string::npos ? std::string::npos : endToken - offset));
        if (endToken == std::string::npos) break;
        offset = endToken + 1;
    }

    std::vector<std::size_t> pdTokenIndexes;
    for (std::size_t tokenIndex = 0; tokenIndex < tokens.size(); ++tokenIndex) {
        const auto& token = tokens[tokenIndex];
        if (token.rfind("PD", 0) != 0) continue;
        pdTokenIndexes.push_back(tokenIndex);
        if (token.size() > 80) {
            std::cerr << "Oversized HP-GL PD command was not chunked: " << token.size() << " bytes.\\n";
            return 1;
        }
        ++pdCommands;

        std::size_t pairStart = 2;
        while (pairStart < token.size()) {
            const auto comma = token.find(',', pairStart);
            if (comma == std::string::npos) {
                std::cerr << "Malformed coordinate pair in chunked PD command.\\n";
                return 1;
            }
            const auto nextComma = token.find(',', comma + 1);
            const std::string xText = token.substr(pairStart, comma - pairStart);
            const std::string yText = token.substr(
                comma + 1,
                nextComma == std::string::npos ? std::string::npos : nextComma - comma - 1);
            try {
                finalX += std::stoll(xText);
                finalY += std::stoll(yText);
            } catch (...) {
                std::cerr << "Invalid coordinate in chunked PD command.\\n";
                return 1;
            }
            ++pdPairs;
            if (nextComma == std::string::npos) break;
            pairStart = nextComma + 1;
        }
    }

    bool penUpBetweenChunks = false;
    for (std::size_t i = 1; i < pdTokenIndexes.size(); ++i) {
        for (std::size_t tokenIndex = pdTokenIndexes[i - 1] + 1;
             tokenIndex < pdTokenIndexes[i]; ++tokenIndex) {
            if (tokens[tokenIndex].rfind("PU", 0) == 0)
                penUpBetweenChunks = true;
        }
    }
    if (pdCommands < 2 || pdPairs != kLongCurvePoints ||
        finalX != 0 || finalY != 0 || penUpBetweenChunks) {
        std::cerr << "FreeHand circle HP-GL chunking regression FAILED; commands="
                  << pdCommands << "; pairs=" << pdPairs
                  << "; circle closure delta=" << finalX << "," << finalY
                  << "; penUpBetweenChunks=" << (penUpBetweenChunks ? "yes" : "no") << "\\n";
        return 1;
    }
    std::cout << "PASS: exact 64-segment FreeHand circle is split into bounded PD commands, closes at its start, and never lifts the pen between chunks.\\n";

    return 0;
}
