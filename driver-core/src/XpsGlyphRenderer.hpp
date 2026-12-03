#pragma once

#include <windows.h>
#include <dwrite.h>

#include "XpsGeometry.hpp"

#include <string>
#include <vector>

namespace hosaco::xps {

struct XpsGlyphRun {
    std::vector<UINT16> glyphIndices;
    std::vector<FLOAT> advancesDip;
    std::vector<DWRITE_GLYPH_OFFSET> offsetsDip;
};

// Builds only a strict one-BMP-code-unit to one-glyph left-to-right run.
// Complex clusters, surrogate pairs and shaping-dependent text are rejected.
HRESULT buildXpsGlyphRun(
    IDWriteFontFace* fontFace,
    const std::wstring& unicodeString,
    const std::wstring& indices,
    FLOAT fontRenderingEmSize,
    XpsGlyphRun& run) noexcept;

// Converts a DirectWrite outline into closed, bounded vector contours.
// DirectWrite's upward-positive outline Y axis is inverted to XPS page Y.
HRESULT renderXpsGlyphRunOutline(
    IDWriteFontFace* fontFace,
    const XpsGlyphRun& run,
    FLOAT fontRenderingEmSize,
    std::vector<Figure>& figures) noexcept;

} // namespace hosaco::xps
