#pragma once

#include <windows.h>
#include <dwrite.h>

#include "XpsGeometry.hpp"

#include <cstddef>
#include <string>
#include <vector>

namespace hosaco::xps {

struct XpsGlyphRun {
    std::vector<UINT16> glyphIndices;
    std::vector<FLOAT> advancesDip;
    std::vector<DWRITE_GLYPH_OFFSET> offsetsDip;
    bool isRightToLeft{false};
};

enum class XpsGlyphFillValidation : unsigned {
    Valid = 0,
    WrongLength,
    MissingHashPrefix,
    InvalidHexDigit,
    FullyTransparent
};

// Validate the strict XPS sRGB solid-color forms #RRGGBB and #AARRGGBB.
// The 6-digit form has an implicit opaque alpha channel (0xFF).
// invalidDigitIndex receives the offending string index for InvalidHexDigit.
XpsGlyphFillValidation validateXpsGlyphFill(
    const std::wstring& fill,
    std::size_t* invalidDigitIndex = nullptr) noexcept;


// Builds a BMP glyph run from XPS Indices, including validated multi-code-unit
// clusters supplied by the print producer. RTL runs require explicit Indices so
// contextual shaping is not guessed from nominal Unicode cmap mappings.
// Surrogate pairs and arbitrary Unicode shaping remain unsupported.
HRESULT buildXpsGlyphRun(
    IDWriteFontFace* fontFace,
    const std::wstring& unicodeString,
    const std::wstring& indices,
    FLOAT fontRenderingEmSize,
    XpsGlyphRun& run,
    bool isRightToLeft = false) noexcept;

// Converts a DirectWrite outline into closed, bounded vector contours.
// DirectWrite's upward-positive outline Y axis is inverted to XPS page Y.
HRESULT renderXpsGlyphRunOutline(
    IDWriteFontFace* fontFace,
    const XpsGlyphRun& run,
    FLOAT fontRenderingEmSize,
    std::vector<Figure>& figures) noexcept;

} // namespace hosaco::xps
