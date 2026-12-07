#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace hosaco::xps {

struct XpsFontPartReference {
    // The part URI without an optional TrueType Collection face-index fragment.
    std::wstring partUri;
    std::uint32_t collectionFaceIndex{0};
    bool hasCollectionFaceIndex{false};
};

// Splits a FontUri into its part URI and optional decimal TTC face index.
// The URI is preserved for IFixedPage::GetPagePart; this function does not
// resolve relative paths or infer font content types.
bool parseXpsFontPartReference(const std::wstring& fontUri,
                               XpsFontPartReference& reference);

// Extracts the ECMA-388 XOR key from the GUID-shaped final path segment of
// an obfuscated-font part URI. Call only when the OPC content type identifies
// application/vnd.ms-package.obfuscated-opentype.
bool getXpsFontObfuscationKey(const XpsFontPartReference& reference,
                              std::array<std::uint8_t, 16>& key);

// De-obfuscates the first 32 bytes in place, as specified by ECMA-388.
// Returns false without modifying the buffer when it is shorter than 32 bytes.
bool deobfuscateXpsFontData(std::vector<std::uint8_t>& fontData,
                            const std::array<std::uint8_t, 16>& key) noexcept;

} // namespace hosaco::xps
