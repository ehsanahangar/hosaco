#include "XpsFontResourceReader.hpp"

#include <oleauto.h>
#include <wrl/client.h>

#include <array>
#include <cwchar>
#include <new>
#include <utility>

#include "../src/XpsFontResources.hpp"

#pragma comment(lib, "oleaut32.lib")

using Microsoft::WRL::ComPtr;

namespace hosaco::xps {
namespace {

constexpr std::size_t kMaxEmbeddedFontBytes = 64u * 1024u * 1024u;
constexpr std::size_t kFontReadChunkBytes = 64u * 1024u;

struct BstrOwner {
    BSTR value{nullptr};
    ~BstrOwner() { if (value) ::SysFreeString(value); }
};

HRESULT ReadFontBytes(IPrintReadStream* stream,
                      std::vector<std::uint8_t>& bytes) {
    if (!stream) return E_POINTER;

    std::vector<std::uint8_t> buffer(kFontReadChunkBytes);
    BOOL eof = FALSE;
    while (!eof) {
        ULONG received = 0;
        const HRESULT hr = stream->ReadBytes(
            reinterpret_cast<BYTE*>(buffer.data()),
            static_cast<ULONG>(buffer.size()),
            &received,
            &eof);
        if (FAILED(hr)) return hr;
        if (received > buffer.size()) return E_UNEXPECTED;
        if (received > kMaxEmbeddedFontBytes - bytes.size())
            return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);

        if (received != 0) {
            bytes.insert(bytes.end(), buffer.begin(), buffer.begin() + received);
        } else if (!eof) {
            return E_FAIL;
        }
    }

    return bytes.empty()
        ? HRESULT_FROM_WIN32(ERROR_INVALID_DATA)
        : S_OK;
}

bool IsContentType(const std::wstring& actual, const wchar_t* expected) noexcept {
    return _wcsicmp(actual.c_str(), expected) == 0;
}

bool HasOpenTypeSignature(const std::vector<std::uint8_t>& bytes) noexcept {
    if (bytes.size() < 4) return false;
    const auto* p = bytes.data();
    return (p[0] == 0x00 && p[1] == 0x01 && p[2] == 0x00 && p[3] == 0x00) ||
           (p[0] == 'O' && p[1] == 'T' && p[2] == 'T' && p[3] == 'O') ||
           (p[0] == 't' && p[1] == 'r' && p[2] == 'u' && p[3] == 'e') ||
           (p[0] == 't' && p[1] == 'y' && p[2] == 'p' && p[3] == '1') ||
           (p[0] == 't' && p[1] == 't' && p[2] == 'c' && p[3] == 'f');
}

} // namespace

HRESULT readXpsEmbeddedFontResource(
    IFixedPage* fixedPage,
    const std::wstring& fontUri,
    XpsEmbeddedFontResource& resource) noexcept {
    resource = XpsEmbeddedFontResource{};
    if (!fixedPage) return E_POINTER;

    try {
        XpsFontPartReference reference;
        if (!parseXpsFontPartReference(fontUri, reference)) {
            return HRESULT_FROM_WIN32(ERROR_INVALID_NAME);
        }

        // GetPagePart resolves only parts related to this FixedPage. The TTC
        // face-index fragment is metadata for DirectWrite, not part of the
        // package-part URI passed to the filter pipeline.
        ComPtr<IUnknown> partObject;
        HRESULT hr = fixedPage->GetPagePart(
            reference.partUri.c_str(),
            partObject.GetAddressOf());
        if (FAILED(hr)) return hr;
        if (!partObject) return E_UNEXPECTED;

        ComPtr<IPartFont> fontPart;
        hr = partObject.As(&fontPart);
        if (FAILED(hr)) return hr;

        BstrOwner contentTypeBstr;
        EXpsFontOptions fontOptions = Font_Normal;
        hr = fontPart->GetFontProperties(&contentTypeBstr.value, &fontOptions);
        if (FAILED(hr)) return hr;
        if (!contentTypeBstr.value) return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);

        std::wstring contentType(
            contentTypeBstr.value,
            ::SysStringLen(contentTypeBstr.value));

        const bool obfuscated = IsContentType(
            contentType,
            L"application/vnd.ms-package.obfuscated-opentype");
        const bool normal = IsContentType(
            contentType,
            L"application/vnd.ms-opentype");
        if (!normal && !obfuscated) {
            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
        }

        if ((obfuscated && fontOptions != Font_Obfusticate) ||
            (normal && fontOptions != Font_Normal)) {
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        }

        // Honor the font embedding restriction reported by the XPS part.
        // PreviewPrint is sufficient here because this code runs only in the
        // Windows print pipeline; NoEmbedding is rejected fail-closed.
        ComPtr<IPartFont2> fontPart2;
        hr = partObject.As(&fontPart2);
        if (FAILED(hr)) return hr;

        EXpsFontRestriction restriction = Xps_Restricted_Font_NoEmbedding;
        hr = fontPart2->GetFontRestriction(&restriction);
        if (FAILED(hr)) return hr;

        switch (restriction) {
        case Xps_Restricted_Font_Installable:
        case Xps_Restricted_Font_PreviewPrint:
        case Xps_Restricted_Font_Editable:
            break;
        case Xps_Restricted_Font_NoEmbedding:
            return HRESULT_FROM_WIN32(ERROR_ACCESS_DENIED);
        default:
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        }

        ComPtr<IPartBase> partBase;
        hr = partObject.As(&partBase);
        if (FAILED(hr)) return hr;

        ComPtr<IPrintReadStream> fontStream;
        hr = partBase->GetStream(fontStream.GetAddressOf());
        if (FAILED(hr)) return hr;
        if (!fontStream) return E_UNEXPECTED;

        XpsEmbeddedFontResource loaded;
        loaded.partUri = reference.partUri;
        loaded.contentType = contentType;
        loaded.collectionFaceIndex = reference.collectionFaceIndex;
        loaded.hasCollectionFaceIndex = reference.hasCollectionFaceIndex;
        loaded.restriction = restriction;

        hr = ReadFontBytes(fontStream.Get(), loaded.bytes);
        if (FAILED(hr)) return hr;

        // The OPC content type, not the file extension, is authoritative.
        // Some filter-pipeline providers may expose the font part already
        // de-obfuscated even while retaining the original obfuscated content
        // type. Detect a valid SFNT header first so that the XPS GUID XOR is
        // never applied twice. Otherwise perform the ECMA-388 first-32-byte
        // XOR exactly once and verify that it restores a recognized SFNT header.
        const bool streamAlreadyDeobfuscated = HasOpenTypeSignature(loaded.bytes);
        if (obfuscated && !streamAlreadyDeobfuscated) {
            std::array<std::uint8_t, 16> key{};
            if (!getXpsFontObfuscationKey(reference, key) ||
                !deobfuscateXpsFontData(loaded.bytes, key)) {
                return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            }
        }

        if (!HasOpenTypeSignature(loaded.bytes)) {
            Trace(streamAlreadyDeobfuscated
                ? "Embedded XPS font stream signature check failed unexpectedly."
                : "Embedded XPS font stream remained non-SFNT after one GUID de-obfuscation pass.");
            return HRESULT_FROM_WIN32(0x6315);
        }
        if (obfuscated && streamAlreadyDeobfuscated) {
            Trace("Filter-pipeline font stream was already de-obfuscated; skipped a second GUID XOR pass.");
        }

        resource = std::move(loaded);
        return S_OK;
    } catch (const std::bad_alloc&) {
        resource = XpsEmbeddedFontResource{};
        return E_OUTOFMEMORY;
    } catch (...) {
        resource = XpsEmbeddedFontResource{};
        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    }
}

} // namespace hosaco::xps
