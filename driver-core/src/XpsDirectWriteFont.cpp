#include "XpsDirectWriteFont.hpp"

#include <wrl/client.h>

#include <cstring>
#include <limits>
#include <new>
#include <utility>

namespace hosaco::xps {
namespace {

using Microsoft::WRL::ComPtr;

constexpr UINT32 kFontFileReferenceKey = 0x484F5341u; // "HOSA"
constexpr std::size_t kMaxDirectWriteFontBytes = 64u * 1024u * 1024u;

HRESULT IdentifyDirectWriteNotSupported(HRESULT hr, DWORD diagnosticCode) noexcept {
    // Preserve the exact public result except for ERROR_NOT_SUPPORTED, whose
    // originating DirectWrite operation is otherwise lost in the XPS event log.
    return hr == HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED)
        ? HRESULT_FROM_WIN32(diagnosticCode)
        : hr;
}

class MemoryFontFileStream final : public IDWriteFontFileStream {
public:
    explicit MemoryFontFileStream(
        std::shared_ptr<const std::vector<std::uint8_t>> bytes) noexcept
        : bytes_(std::move(bytes)) {}

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) noexcept override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IDWriteFontFileStream)) {
            *object = static_cast<IDWriteFontFileStream*>(this);
            AddRef();
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    ULONG STDMETHODCALLTYPE AddRef() noexcept override {
        return static_cast<ULONG>(InterlockedIncrement(&references_));
    }

    ULONG STDMETHODCALLTYPE Release() noexcept override {
        const LONG remaining = InterlockedDecrement(&references_);
        if (remaining == 0) delete this;
        return static_cast<ULONG>(remaining);
    }

    HRESULT STDMETHODCALLTYPE ReadFileFragment(
        void const** fragmentStart,
        UINT64 fileOffset,
        UINT64 fragmentSize,
        void** fragmentContext) noexcept override {
        if (!fragmentStart || !fragmentContext) return E_POINTER;
        *fragmentStart = nullptr;
        *fragmentContext = nullptr;
        if (!bytes_) return E_UNEXPECTED;

        const UINT64 fileSize = static_cast<UINT64>(bytes_->size());
        if (fileOffset > fileSize || fragmentSize > fileSize - fileOffset)
            return E_INVALIDARG;

        *fragmentStart = bytes_->data() + static_cast<std::size_t>(fileOffset);
        return S_OK;
    }

    void STDMETHODCALLTYPE ReleaseFileFragment(void* fragmentContext) noexcept override {
        (void)fragmentContext;
        // The stream's shared byte buffer remains alive until this stream is released.
    }

    HRESULT STDMETHODCALLTYPE GetFileSize(UINT64* fileSize) noexcept override {
        if (!fileSize) return E_POINTER;
        if (!bytes_) return E_UNEXPECTED;
        *fileSize = static_cast<UINT64>(bytes_->size());
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE GetLastWriteTime(UINT64* lastWriteTime) noexcept override {
        if (!lastWriteTime) return E_POINTER;
        *lastWriteTime = 0;
        return S_OK;
    }

private:
    ~MemoryFontFileStream() = default;

    volatile LONG references_{1};
    std::shared_ptr<const std::vector<std::uint8_t>> bytes_;
};

class MemoryFontFileLoader final : public IDWriteFontFileLoader {
public:
    explicit MemoryFontFileLoader(
        std::shared_ptr<const std::vector<std::uint8_t>> bytes) noexcept
        : bytes_(std::move(bytes)) {}

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) noexcept override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IDWriteFontFileLoader)) {
            *object = static_cast<IDWriteFontFileLoader*>(this);
            AddRef();
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    ULONG STDMETHODCALLTYPE AddRef() noexcept override {
        return static_cast<ULONG>(InterlockedIncrement(&references_));
    }

    ULONG STDMETHODCALLTYPE Release() noexcept override {
        const LONG remaining = InterlockedDecrement(&references_);
        if (remaining == 0) delete this;
        return static_cast<ULONG>(remaining);
    }

    HRESULT STDMETHODCALLTYPE CreateStreamFromKey(
        void const* fontFileReferenceKey,
        UINT32 fontFileReferenceKeySize,
        IDWriteFontFileStream** fontFileStream) noexcept override {
        if (!fontFileStream) return E_POINTER;
        *fontFileStream = nullptr;
        if (!fontFileReferenceKey || fontFileReferenceKeySize != sizeof(kFontFileReferenceKey))
            return E_INVALIDARG;

        UINT32 suppliedKey = 0;
        std::memcpy(&suppliedKey, fontFileReferenceKey, sizeof(suppliedKey));
        if (suppliedKey != kFontFileReferenceKey || !bytes_ || bytes_->empty())
            return E_INVALIDARG;

        auto* stream = new (std::nothrow) MemoryFontFileStream(bytes_);
        if (!stream) return E_OUTOFMEMORY;
        *fontFileStream = stream;
        return S_OK;
    }

private:
    ~MemoryFontFileLoader() = default;

    volatile LONG references_{1};
    std::shared_ptr<const std::vector<std::uint8_t>> bytes_;
};

} // namespace

struct XpsDirectWriteFont::Impl {
    ComPtr<IDWriteFactory> factory;
    ComPtr<MemoryFontFileLoader> loader;
    ComPtr<IDWriteFontFile> fontFile;
    ComPtr<IDWriteFontFace> fontFace;
    bool loaderRegistered{false};

    ~Impl() {
        // DirectWrite must release every file/face stream before the loader is
        // unregistered. The stream itself owns a shared reference to the bytes.
        fontFace.Reset();
        fontFile.Reset();
        if (loaderRegistered && factory && loader) {
            (void)factory->UnregisterFontFileLoader(loader.Get());
        }
        loader.Reset();
        factory.Reset();
    }
};

XpsDirectWriteFont::XpsDirectWriteFont() noexcept = default;

XpsDirectWriteFont::~XpsDirectWriteFont() = default;

HRESULT XpsDirectWriteFont::create(
    const std::vector<std::uint8_t>& fontBytes,
    std::uint32_t collectionFaceIndex) noexcept {
    reset();
    if (fontBytes.size() < 4 || fontBytes.size() > kMaxDirectWriteFontBytes)
        return E_INVALIDARG;

    try {
        auto next = std::make_unique<Impl>();
        const auto data = std::make_shared<const std::vector<std::uint8_t>>(fontBytes);

        HRESULT hr = DWriteCreateFactory(
            DWRITE_FACTORY_TYPE_ISOLATED,
            __uuidof(IDWriteFactory),
            reinterpret_cast<IUnknown**>(next->factory.GetAddressOf()));
        if (FAILED(hr)) return IdentifyDirectWriteNotSupported(hr, 0x6316);

        auto* rawLoader = new (std::nothrow) MemoryFontFileLoader(data);
        if (!rawLoader) return E_OUTOFMEMORY;
        next->loader.Attach(rawLoader);

        hr = next->factory->RegisterFontFileLoader(next->loader.Get());
        if (FAILED(hr)) return IdentifyDirectWriteNotSupported(hr, 0x6317);
        next->loaderRegistered = true;

        const UINT32 key = kFontFileReferenceKey;
        hr = next->factory->CreateCustomFontFileReference(
            &key,
            static_cast<UINT32>(sizeof(key)),
            next->loader.Get(),
            next->fontFile.GetAddressOf());
        if (FAILED(hr)) return IdentifyDirectWriteNotSupported(hr, 0x6318);

        // Validate the de-obfuscated SFNT header before asking DirectWrite to
        // analyze the custom memory-backed font. Distinct private HRESULTs let
        // the CI PrintService event identify whether XPS de-obfuscation produced
        // an invalid signature or DirectWrite rejected an otherwise plausible
        // SFNT. No font bytes are written to disk or emitted to diagnostics.
        const bool sfntSignature =
            (fontBytes[0] == 0x00 && fontBytes[1] == 0x01 &&
             fontBytes[2] == 0x00 && fontBytes[3] == 0x00) ||
            (fontBytes[0] == 'O' && fontBytes[1] == 'T' &&
             fontBytes[2] == 'T' && fontBytes[3] == 'O') ||
            (fontBytes[0] == 't' && fontBytes[1] == 'r' &&
             fontBytes[2] == 'u' && fontBytes[3] == 'e') ||
            (fontBytes[0] == 't' && fontBytes[1] == 'y' &&
             fontBytes[2] == 'p' && fontBytes[3] == '1') ||
            (fontBytes[0] == 't' && fontBytes[1] == 't' &&
             fontBytes[2] == 'c' && fontBytes[3] == 'f');
        if (!sfntSignature) return HRESULT_FROM_WIN32(0x6310);

        BOOL supported = FALSE;
        DWRITE_FONT_FILE_TYPE fileType = DWRITE_FONT_FILE_TYPE_UNKNOWN;
        DWRITE_FONT_FACE_TYPE faceType = DWRITE_FONT_FACE_TYPE_UNKNOWN;
        UINT32 numberOfFaces = 0;
        hr = next->fontFile->Analyze(&supported, &fileType, &faceType, &numberOfFaces);
        if (FAILED(hr)) return IdentifyDirectWriteNotSupported(hr, 0x6319);
        if (!supported) return HRESULT_FROM_WIN32(0x6311);
        if (fileType == DWRITE_FONT_FILE_TYPE_UNKNOWN)
            return HRESULT_FROM_WIN32(0x6312);
        if (faceType == DWRITE_FONT_FACE_TYPE_UNKNOWN)
            return HRESULT_FROM_WIN32(0x6313);
        if (numberOfFaces == 0) return HRESULT_FROM_WIN32(0x6314);

        if (faceType == DWRITE_FONT_FACE_TYPE_TRUETYPE_COLLECTION) {
            if (collectionFaceIndex >= numberOfFaces) return E_INVALIDARG;
        } else if (collectionFaceIndex != 0) {
            return E_INVALIDARG;
        }

        IDWriteFontFile* files[] = { next->fontFile.Get() };
        hr = next->factory->CreateFontFace(
            faceType,
            1,
            files,
            collectionFaceIndex,
            DWRITE_FONT_SIMULATIONS_NONE,
            next->fontFace.GetAddressOf());
        if (FAILED(hr)) return IdentifyDirectWriteNotSupported(hr, 0x631A);

        impl_ = std::move(next);
        return S_OK;
    } catch (const std::bad_alloc&) {
        reset();
        return E_OUTOFMEMORY;
    } catch (...) {
        reset();
        return E_FAIL;
    }
}

void XpsDirectWriteFont::reset() noexcept {
    impl_.reset();
}

IDWriteFontFace* XpsDirectWriteFont::get() const noexcept {
    return impl_ ? impl_->fontFace.Get() : nullptr;
}

UINT32 XpsDirectWriteFont::glyphCount() const noexcept {
    return impl_ && impl_->fontFace ? impl_->fontFace->GetGlyphCount() : 0;
}

} // namespace hosaco::xps
