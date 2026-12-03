#pragma once

#include <windows.h>
#include <dwrite.h>

#include <cstdint>
#include <memory>
#include <vector>

namespace hosaco::xps {

// Owns one DirectWrite font face backed by caller-supplied in-memory bytes.
// Uses the Windows 7+ custom loader API so the same path works on Windows 8/8.1.
// No font file is written to disk and no system font is installed.
class XpsDirectWriteFont final {
public:
    XpsDirectWriteFont() noexcept = default;
    ~XpsDirectWriteFont();

    XpsDirectWriteFont(const XpsDirectWriteFont&) = delete;
    XpsDirectWriteFont& operator=(const XpsDirectWriteFont&) = delete;
    XpsDirectWriteFont(XpsDirectWriteFont&&) = delete;
    XpsDirectWriteFont& operator=(XpsDirectWriteFont&&) = delete;

    HRESULT create(const std::vector<std::uint8_t>& fontBytes,
                   std::uint32_t collectionFaceIndex = 0) noexcept;
    void reset() noexcept;

    IDWriteFontFace* get() const noexcept;
    UINT32 glyphCount() const noexcept;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

} // namespace hosaco::xps
