#pragma once

#include <windows.h>
#include <filterpipeline.h>

#include <cstdint>
#include <string>
#include <vector>

namespace hosaco::xps {

struct XpsEmbeddedFontResource {
    std::wstring partUri;
    std::wstring contentType;
    std::uint32_t collectionFaceIndex{0};
    bool hasCollectionFaceIndex{false};
    EXpsFontRestriction restriction{Xps_Restricted_Font_Installable};
    std::vector<std::uint8_t> bytes;
};

// Reads one page-related embedded OpenType font part into bounded memory.
// The caller must keep the returned bytes private to the current print job.
// No temporary font file is created and no system font is installed.
HRESULT readXpsEmbeddedFontResource(
    IFixedPage* fixedPage,
    const std::wstring& fontUri,
    XpsEmbeddedFontResource& resource) noexcept;

} // namespace hosaco::xps
