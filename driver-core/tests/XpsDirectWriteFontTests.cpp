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

        UINT32 clusterSource = static_cast<UINT32>(L'H');
        UINT16 clusterGlyph = 0;
        require(SUCCEEDED(font.get()->GetGlyphIndices(&clusterSource, 1, &clusterGlyph)) &&
                clusterGlyph != 0,
                "The test font must provide a nominal glyph for cluster fixtures.");

        const std::wstring oneGlyphClusterIndices = L"(2:1)" + std::to_wstring(clusterGlyph);
        hosaco::xps::XpsGlyphRun oneGlyphClusterRun;
        const HRESULT oneGlyphClusterHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"AB", oneGlyphClusterIndices, 36.0f, oneGlyphClusterRun);
        require(SUCCEEDED(oneGlyphClusterHr) &&
                oneGlyphClusterRun.glyphIndices.size() == 1,
                "XPS (2:1) cluster mapping must map two Unicode code units to one explicit glyph.");

        UINT32 twoGlyphSources[2]{
            static_cast<UINT32>(L'H'),
            static_cast<UINT32>(L'A')
        };
        UINT16 twoClusterGlyphs[2]{};
        require(SUCCEEDED(font.get()->GetGlyphIndices(twoGlyphSources, 2, twoClusterGlyphs)) &&
                twoClusterGlyphs[0] != 0 && twoClusterGlyphs[1] != 0,
                "The test font must provide two glyphs for a one-to-two cluster fixture.");
        const std::wstring twoGlyphClusterIndices =
            L"(1:2)" + std::to_wstring(twoClusterGlyphs[0]) +
            L";" + std::to_wstring(twoClusterGlyphs[1]);
        hosaco::xps::XpsGlyphRun twoGlyphClusterRun;
        const HRESULT twoGlyphClusterHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"H", twoGlyphClusterIndices, 36.0f, twoGlyphClusterRun);
        require(SUCCEEDED(twoGlyphClusterHr) &&
                twoGlyphClusterRun.glyphIndices.size() == 2,
                "XPS (1:2) cluster mapping must map one Unicode code unit to two explicit glyphs.");

        hosaco::xps::XpsGlyphRun rejectedRun;
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"AB", L"(2:1)", 36.0f, rejectedRun)),
                "Contextual clusters without an explicit glyph index must fail closed.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"A", L"(2:1)" + std::to_wstring(clusterGlyph),
                    36.0f, rejectedRun)),
                "Cluster mappings that consume beyond UnicodeString must be rejected.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"A", L"65535", 36.0f, rejectedRun)),
                "Glyph indices outside the embedded font face must be rejected.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"\U0001F600", L"", 36.0f, rejectedRun)),
                "Surrogate-pair/non-BMP Unicode must fail closed in this first subset.");

        UINT32 arabicCodePoints[2]{0x0628u, 0x0627u}; // Beh, Alef
        UINT16 arabicGlyphs[2]{};
        require(SUCCEEDED(font.get()->GetGlyphIndices(arabicCodePoints, 2, arabicGlyphs)) &&
                arabicGlyphs[0] != 0 && arabicGlyphs[1] != 0,
                "The test font must contain Arabic Beh and Alef glyphs.");
        const std::wstring rtlIndices =
            std::to_wstring(arabicGlyphs[0]) + L";" + std::to_wstring(arabicGlyphs[1]);
        hosaco::xps::XpsGlyphRun rtlRun;
        const HRESULT rtlBuildHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"\u0628\u0627", rtlIndices, 36.0f, rtlRun, true);
        require(SUCCEEDED(rtlBuildHr) && rtlRun.isRightToLeft &&
                rtlRun.glyphIndices.size() == 2,
                "A pre-shaped XPS RTL glyph run with explicit Indices must be accepted.");
        std::vector<hosaco::xps::Figure> rtlOutlines;
        const HRESULT rtlOutlineHr = hosaco::xps::renderXpsGlyphRunOutline(
            font.get(), rtlRun, 36.0f, rtlOutlines);
        require(SUCCEEDED(rtlOutlineHr) && !rtlOutlines.empty(),
                "DirectWrite must outline an RTL glyph run using right-to-left advances.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"\u0628\u0627", L"", 36.0f, rejectedRun, true)),
                "RTL runs without shaped XPS Indices must fail closed.");
        hosaco::xps::XpsGlyphRun rtlCmapFallbackRun;
        const std::wstring rtlMixedIndices =
            std::to_wstring(arabicGlyphs[0]) + L";,100";
        const HRESULT rtlCmapFallbackHr = hosaco::xps::buildXpsGlyphRun(
            font.get(), L"\u0628\u0627", rtlMixedIndices, 36.0f,
            rtlCmapFallbackRun, true);
        require(SUCCEEDED(rtlCmapFallbackHr) &&
                rtlCmapFallbackRun.isRightToLeft &&
                rtlCmapFallbackRun.glyphIndices.size() == 2 &&
                rtlCmapFallbackRun.glyphIndices[0] == arabicGlyphs[0] &&
                rtlCmapFallbackRun.glyphIndices[1] == arabicGlyphs[1] &&
                std::abs(rtlCmapFallbackRun.advancesDip[1] - 36.0f) < 0.001f,
                "An RTL XPS Indices entry with an empty GlyphIndex must use the one-to-one font cmap mapping.");
        std::vector<hosaco::xps::Figure> rtlCmapFallbackOutlines;
        const HRESULT rtlCmapFallbackOutlineHr = hosaco::xps::renderXpsGlyphRunOutline(
            font.get(), rtlCmapFallbackRun, 36.0f, rtlCmapFallbackOutlines);
        require(SUCCEEDED(rtlCmapFallbackOutlineHr) && !rtlCmapFallbackOutlines.empty(),
                "DirectWrite must outline an RTL run that mixes explicit GlyphIndex and permitted cmap fallback.");
        require(FAILED(hosaco::xps::buildXpsGlyphRun(
                    font.get(), L"\u0628\u0627", L"(2:1),100", 36.0f,
                    rejectedRun, true)),
                "RTL contextual clusters without an explicit GlyphIndex must fail closed.");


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
