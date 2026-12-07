#include "XpsFontResources.hpp"

#include <cwctype>
#include <limits>
#include <string_view>
#include <utility>

namespace hosaco::xps {
namespace {

int hexValue(wchar_t value) noexcept {
    if (value >= L'0' && value <= L'9') return static_cast<int>(value - L'0');
    if (value >= L'a' && value <= L'f') return static_cast<int>(value - L'a' + 10);
    if (value >= L'A' && value <= L'F') return static_cast<int>(value - L'A' + 10);
    return -1;
}

bool parseGuidSegment(const std::wstring& segment,
                      std::array<std::uint8_t, 16>& bytes) noexcept {
    std::wstring_view guid(segment);
    const auto extension = guid.find(L'.');
    if (extension != std::wstring_view::npos) {
        if (extension != 36 || extension + 1 >= guid.size()) return false;
        guid = guid.substr(0, extension);
    }
    if (guid.size() != 36 ||
        guid[8] != L'-' || guid[13] != L'-' ||
        guid[18] != L'-' || guid[23] != L'-') {
        return false;
    }

    std::size_t source = 0;
    for (std::size_t i = 0; i < bytes.size(); ++i) {
        while (source < guid.size() && guid[source] == L'-') ++source;
        if (source + 1 >= guid.size()) return false;
        const int high = hexValue(guid[source]);
        const int low = hexValue(guid[source + 1]);
        if (high < 0 || low < 0) return false;
        bytes[i] = static_cast<std::uint8_t>((high << 4) | low);
        source += 2;
    }
    return source == guid.size();
}

} // namespace

bool parseXpsFontPartReference(const std::wstring& fontUri,
                               XpsFontPartReference& reference) {
    if (fontUri.empty() || fontUri.size() > 4096) return false;

    for (wchar_t ch : fontUri) {
        if (ch <= 0x20 || ch == 0x7f || ch == L'\\' || ch == L'?') return false;
    }

    XpsFontPartReference parsed;
    const auto fragment = fontUri.find(L'#');
    if (fragment != std::wstring::npos) {
        if (fontUri.find(L'#', fragment + 1) != std::wstring::npos ||
            fragment + 1 >= fontUri.size()) {
            return false;
        }

        std::uint32_t index = 0;
        for (std::size_t i = fragment + 1; i < fontUri.size(); ++i) {
            const wchar_t digit = fontUri[i];
            if (digit < L'0' || digit > L'9') return false;
            const std::uint32_t value = static_cast<std::uint32_t>(digit - L'0');
            if (index > (std::numeric_limits<std::uint32_t>::max() - value) / 10u)
                return false;
            index = index * 10u + value;
        }
        parsed.collectionFaceIndex = index;
        parsed.hasCollectionFaceIndex = true;
        parsed.partUri.assign(fontUri, 0, fragment);
    } else {
        parsed.partUri = fontUri;
    }

    if (parsed.partUri.empty() || parsed.partUri.back() == L'/' ||
        parsed.partUri.find(L'?') != std::wstring::npos ||
        parsed.partUri.find(L'#') != std::wstring::npos) {
        return false;
    }

    reference = std::move(parsed);
    return true;
}

bool getXpsFontObfuscationKey(const XpsFontPartReference& reference,
                              std::array<std::uint8_t, 16>& key) {
    if (reference.partUri.empty() ||
        reference.partUri.back() == L'/' ||
        reference.partUri.find(L'\\') != std::wstring::npos ||
        reference.partUri.find(L'?') != std::wstring::npos ||
        reference.partUri.find(L'#') != std::wstring::npos) {
        return false;
    }

    const auto slash = reference.partUri.find_last_of(L'/');
    const std::wstring segment = reference.partUri.substr(
        slash == std::wstring::npos ? 0 : slash + 1);
    std::array<std::uint8_t, 16> guidBytes{};
    if (!parseGuidSegment(segment, guidBytes)) return false;

    // ECMA-388 orders the key as B37..B30,B20,B21,B10,B11,B00..B03.
    // The part-name GUID writes these byte placeholders in reverse order,
    // so the de-obfuscation key is the reverse of the parsed byte pairs.
    std::array<std::uint8_t, 16> parsedKey{};
    for (std::size_t i = 0; i < parsedKey.size(); ++i)
        parsedKey[i] = guidBytes[parsedKey.size() - 1 - i];
    key = parsedKey;
    return true;
}

bool deobfuscateXpsFontData(std::vector<std::uint8_t>& fontData,
                            const std::array<std::uint8_t, 16>& key) noexcept {
    if (fontData.size() < 32) return false;
    for (std::size_t i = 0; i < 32; ++i)
        fontData[i] ^= key[i % key.size()];
    return true;
}

} // namespace hosaco::xps
