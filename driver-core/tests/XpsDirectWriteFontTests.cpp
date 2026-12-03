#include "XpsDirectWriteFont.hpp"
#include "XpsGlyphRenderer.hpp"
#include <cmath>

#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
}

int main(int argc, char** argv) {
    try {
        if (argc != 2) {
            std::cerr << "Usage: XpsDirectWriteFontTests <path-to-ttf-or-otf>\n";
            return 2;
        }

        std::ifstream input(argv[1], std::ios::binary);
        if (!input) throw std::runtime_error("Could not open the Windows test font.");
        std::vector<std::uint8_t> fontBytes(
            std::istreambuf_iterator<char>{input},
            std::istreambuf_iterator<char>{});
        require(!fontBytes.empty(), "The test font file is empty.");

        hosaco::xps::XpsDirectWriteFont font;
        const std::vector<std::uint8_t> malformed{0x00, 0x01, 0x02, 0x03};
        require(FAILED(font.create(malformed, 0)),
                "Malformed in-memory font data must be rejected.");
        require(font.get() == nullptr,
                "A rejected font must not leave a partially created font face.");

        // XPS font resources shorter than the four-byte SFNT signature must
        // be rejected before the implementation reads signature bytes.
        const std::vector<std::vector<std::uint8_t>> undersizedFonts{
            {0x00},
            {0x00, 0x01},
            {0x00, 0x01, 0x02}
        };
        for (const auto& undersized : undersizedFonts) {
            require(FAILED(font.create(undersized, 0)),
                    "Font buffers shorter than an SFNT signature must be rejected.");
            require(font.get() == nullptr,
                    "Rejecting an undersized font buffer must not leave a font face.");
        }

        const HRESULT hr = font.create(fontBytes, 0);
        if (FAILED(hr)) {
            std::cerr << "DirectWrite memory-font load failed: 0x"
                      << std::hex << static_cast<unsigned long>(hr) << "\n";
            return 1;
        }

        require(font.get() != nullptr, "DirectWrite did not return a font face.");
        require(font.glyphCount() > 0, "The loaded font face has no glyphs.");

        using hosaco::xps::XpsGlyphFillValidation;
        std::size_t invalidFillIndex = 0;
        require(hosaco::xps::validateXpsGlyphFill(L"#FF000000", &invalidFillIndex) == XpsGlyphFillValidation::Valid,
                "Opaque black XPS Glyphs Fill with explicit alpha must be accepted.");
        require(hosaco::xps::validateXpsGlyphFill(L"#ff000000", &invalidFillIndex) == XpsGlyphFillValidation::Valid,
                "Lowercase ASCII hexadecimal XPS Glyphs Fill with explicit alpha must be accepted.");
        require(hosaco::xps::validateXpsGlyphFill(L"#000000", &invalidFillIndex) == XpsGlyphFillValidation::Valid,
                "Six-digit XPS sRGB Fill must be accepted with implicit opaque alpha.");
        require(hosaco::xps::validateXpsGlyphFill(L"#FFFFFF", &invalidFillIndex) == XpsGlyphFillValidation::Valid,
                "Six-digit XPS sRGB white must be accepted with implicit opaque alpha.");
        require(hosaco::xps::validateXpsGlyphFill(L"#ff0000", &invalidFillIndex) == XpsGlyphFillValidation::Valid,
                "Lowercase six-digit XPS sRGB Fill must be accepted.");
        require(hosaco::xps::validateXpsGlyphFill(L"#00FFFFFF", &invalidFillIndex) == XpsGlyphFillValidation::FullyTransparent,
                "A fully transparent eight-digit XPS Glyphs Fill must fail closed.");
        require(hosaco::xps::validateXpsGlyphFill(L"#FFFF", &invalidFillIndex) == XpsGlyphFillValidation::WrongLength,
                "Unsupported XPS color string lengths must be rejected.");
        require(hosaco::xps::validateXpsGlyphFill(L"FF0000000", &invalidFillIndex) == XpsGlyphFillValidation::MissingHashPrefix,
                "XPS Glyphs Fill without the required hash prefix must be rejected.");
        require(hosaco::xps::validateXpsGlyphFill(L"#GG000000", &invalidFillIndex) == XpsGlyphFillValidation::InvalidHexDigit &&
                invalidFillIndex == 1,
                "A non-hexadecimal eight-digit Glyphs Fill must be identified precisely.");
        require(hosaco::xps::validateXpsGlyphFill(L"#GG0000", &invalidFillIndex) == XpsGlyphFillValidation::InvalidHexDigit &&
                invalidFillIndex == 1,
                "A non-hexadecimal six-digit Glyphs Fill must be identified precisely.");

        hosaco::xps::XpsGlyphRun glyphRun;
        const HRESULT glyphBuildHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"HOSACO", L"", 36.0f, glyphRun);
        require(SUCCEEDED(glyphBuildHr) && glyphRun.glyphIndices.size() == 6,
                "Simple BMP LTR UnicodeString must map one-to-one through the font cmap.");

        std::vector<hosaco::xps::Figure> glyphOutlines;
        const HRESULT glyphOutlineHr = hosaco::xps::renderXpsGlyphRunOutline(
            font.get(), glyphRun, 36.0f, glyphOutlines);
        require(SUCCEEDED(glyphOutlineHr) && !glyphOutlines.empty(),
                "DirectWrite must convert a simple glyph run into vector contours.");
        std::size_t outlinePointCount = 0;
        for (const auto& figure : glyphOutlines) {
            require(figure.closed && figure.points.size() >= 3,
                    "Every captured glyph contour must be closed and contain points.");
            outlinePointCount += figure.points.size();
        }
        require(outlinePointCount >= 30,
                "The simple test word must produce a substantive vector outline.");

        hosaco::xps::XpsGlyphRun explicitRun;
        const HRESULT explicitHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"H", L",100,1.5,-2", 36.0f, explicitRun);
        require(SUCCEEDED(explicitHr) && explicitRun.glyphIndices.size() == 1 &&
                explicitRun.advancesDip.size() == 1 &&
                std::abs(explicitRun.advancesDip[0] - 36.0f) < 0.001f &&
                std::abs(explicitRun.offsetsDip[0].advanceOffset - 0.54f) < 0.001f &&
                std::abs(explicitRun.offsetsDip[0].ascenderOffset + 0.72f) < 0.001f,
                "XPS Indices advance and u/v offsets must convert from hundredths of em.");

        hosaco::xps::XpsGlyphRun rejectedRun;
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"AB", L"(2:1)123", 36.0f, rejectedRun)),
                "Multi-code-unit cluster mappings must fail closed.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"A", L"65535", 36.0f, rejectedRun)),
                "Glyph indices outside the embedded font face must be rejected.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"\U0001F600", L"", 36.0f, rejectedRun)),
                "Surrogate-pair/non-BMP Unicode must fail closed in this first subset.");

        font.reset();
        require(font.get() == nullptr && font.glyphCount() == 0,
                "Reset must release the face, file and registered loader.");

        const HRESULT reloadHr = font.create(fontBytes, 0);
        require(SUCCEEDED(reloadHr),
                "The custom loader must be registerable again after reset.");
        require(font.glyphCount() > 0,
                "Reloading through a fresh in-memory loader must produce glyphs.");

        std::cout << "PASS: DirectWrite loaded a font from memory without a temporary font file; "
                     "malformed bytes were rejected and loader reset/re-registration succeeded.\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << "\n";
        return 1;
    }
}
