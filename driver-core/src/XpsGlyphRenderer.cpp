#include "XpsGlyphRenderer.hpp"

#include <d2d1.h>
#include <wrl/client.h>

#include <algorithm>
#include <cmath>
#include <cwchar>
#include <limits>
#include <new>
#include <string_view>
#include <utility>

namespace hosaco::xps {

XpsGlyphFillValidation validateXpsGlyphFill(
    const std::wstring& fill,
    std::size_t* invalidDigitIndex) noexcept {
    if (invalidDigitIndex) *invalidDigitIndex = 0;
    // XPS sRGB accepts both #RRGGBB and #AARRGGBB. When alpha is
    // omitted, the specification defines it as fully opaque (0xFF).
    if (fill.size() != 7 && fill.size() != 9)
        return XpsGlyphFillValidation::WrongLength;
    if (fill[0] != L'#') return XpsGlyphFillValidation::MissingHashPrefix;

    auto hex = [](wchar_t c) noexcept -> int {
        if (c >= L'0' && c <= L'9') return static_cast<int>(c - L'0');
        if (c >= L'a' && c <= L'f') return static_cast<int>(c - L'a' + 10);
        if (c >= L'A' && c <= L'F') return static_cast<int>(c - L'A' + 10);
        return -1;
    };

    unsigned alphaHigh = 0x0fu;
    unsigned alphaLow = 0x0fu;
    for (std::size_t i = 1; i < fill.size(); ++i) {
        const int digit = hex(fill[i]);
        if (digit < 0) {
            if (invalidDigitIndex) *invalidDigitIndex = i;
            return XpsGlyphFillValidation::InvalidHexDigit;
        }
        if (fill.size() == 9 && i == 1)
            alphaHigh = static_cast<unsigned>(digit);
        if (fill.size() == 9 && i == 2)
            alphaLow = static_cast<unsigned>(digit);
    }

    return (alphaHigh * 16u + alphaLow) == 0u
        ? XpsGlyphFillValidation::FullyTransparent
        : XpsGlyphFillValidation::Valid;
}

namespace {

using Microsoft::WRL::ComPtr;

constexpr std::size_t kMaxGlyphsPerRun = 8192;
constexpr std::size_t kMaxOutlineFigures = 32768;
constexpr std::size_t kMaxOutlinePoints = 250000;
constexpr unsigned kMaxBezierDepth = 14;
constexpr double kOutlineToleranceDip = 0.25;

bool isAsciiDigit(wchar_t value) noexcept {
    return value >= L'0' && value <= L'9';
}

bool parseUnsigned(std::wstring_view text, UINT32& value) noexcept {
    if (text.empty()) return false;
    UINT32 parsed = 0;
    for (wchar_t ch : text) {
        if (!isAsciiDigit(ch)) return false;
        const UINT32 digit = static_cast<UINT32>(ch - L'0');
        if (parsed > ((std::numeric_limits<UINT32>::max)() - digit) / 10u)
            return false;
        parsed = parsed * 10u + digit;
    }
    value = parsed;
    return true;
}

bool parseReal(std::wstring_view text, double& value) {
    if (text.empty()) return false;
    std::wstring copy(text);
    wchar_t* end = nullptr;
    const double parsed = std::wcstod(copy.c_str(), &end);
    if (end == copy.c_str() || !end || *end != L'\0' || !std::isfinite(parsed))
        return false;
    value = parsed;
    return true;
}

bool splitBmpUnicodeString(const std::wstring& text,
                           std::vector<UINT32>& codePoints) {
    codePoints.clear();
    if (text.empty() || text.size() > kMaxGlyphsPerRun) return false;

    codePoints.reserve(text.size());
    for (wchar_t unit : text) {
        const UINT32 value = static_cast<UINT32>(unit);
        // This first subset deliberately excludes surrogate pairs and lone
        // surrogates. Those require code-point/cluster shaping support.
        if ((value >= 0xd800u && value <= 0xdfffu) ||
            value < 0x20u || value == 0x7fu) {
            return false;
        }
        codePoints.push_back(value);
    }
    return !codePoints.empty();
}

bool parseGlyphMapping(std::wstring_view entry,
                       bool& hasClusterMapping,
                       UINT32& clusterCodeUnits,
                       UINT32& clusterGlyphs,
                       bool& hasGlyphIndex,
                       UINT16& glyphIndex,
                       bool& hasAdvance,
                       double& advanceWidth,
                       double& uOffset,
                       double& vOffset) {
    hasClusterMapping = false;
    clusterCodeUnits = 1;
    clusterGlyphs = 1;
    hasGlyphIndex = false;
    glyphIndex = 0;
    hasAdvance = false;
    advanceWidth = 0.0;
    uOffset = 0.0;
    vOffset = 0.0;

    if (entry.empty()) return false;
    std::size_t position = 0;

    if (entry[position] == L'(') {
        const std::size_t close = entry.find(L')', position + 1);
        if (close == std::wstring_view::npos) return false;
        const std::wstring_view cluster = entry.substr(position + 1, close - position - 1);
        const std::size_t colon = cluster.find(L':');
        UINT32 codeUnits = 0;
        UINT32 glyphs = 1;
        if (colon == std::wstring_view::npos) {
            if (!parseUnsigned(cluster, codeUnits)) return false;
        } else {
            if (cluster.find(L':', colon + 1) != std::wstring_view::npos ||
                !parseUnsigned(cluster.substr(0, colon), codeUnits) ||
                !parseUnsigned(cluster.substr(colon + 1), glyphs)) {
                return false;
            }
        }
        if (codeUnits == 0 || glyphs == 0 ||
            codeUnits > kMaxGlyphsPerRun || glyphs > kMaxGlyphsPerRun) {
            return false;
        }
        hasClusterMapping = true;
        clusterCodeUnits = codeUnits;
        clusterGlyphs = glyphs;
        position = close + 1;
    }

    const std::size_t glyphStart = position;
    while (position < entry.size() && isAsciiDigit(entry[position])) ++position;
    if (position > glyphStart) {
        UINT32 parsedGlyph = 0;
        if (!parseUnsigned(entry.substr(glyphStart, position - glyphStart), parsedGlyph) ||
            parsedGlyph > (std::numeric_limits<UINT16>::max)()) {
            return false;
        }
        glyphIndex = static_cast<UINT16>(parsedGlyph);
        hasGlyphIndex = true;
    }

    if (position == entry.size()) return true;
    if (entry[position] != L',') return false;

    // XPS metrics follow the optional glyph index:
    // ,Advance[,uOffset[,vOffset]]. Empty metrics retain their defaults.
    const std::wstring_view metrics = entry.substr(position + 1);
    if (metrics.empty()) return false;

    std::wstring_view fields[3]{};
    std::size_t fieldCount = 0;
    std::size_t start = 0;
    while (true) {
        if (fieldCount >= 3) return false;
        const std::size_t comma = metrics.find(L',', start);
        fields[fieldCount++] = comma == std::wstring_view::npos
            ? metrics.substr(start)
            : metrics.substr(start, comma - start);
        if (comma == std::wstring_view::npos) break;
        start = comma + 1;
    }

    // A trailing comma is malformed; intermediate empty values are allowed.
    if (fields[fieldCount - 1].empty()) return false;
    if (!fields[0].empty()) {
        if (!parseReal(fields[0], advanceWidth) || advanceWidth < 0.0)
            return false;
        hasAdvance = true;
    }
    if (fieldCount >= 2 && !fields[1].empty()) {
        if (!parseReal(fields[1], uOffset)) return false;
    }
    if (fieldCount >= 3 && !fields[2].empty()) {
        if (!parseReal(fields[2], vOffset)) return false;
    }
    return true;
}

double distanceFromLine(Point point, Point start, Point end) noexcept {
    const double dx = end.x - start.x;
    const double dy = end.y - start.y;
    const double lengthSquared = dx * dx + dy * dy;
    if (lengthSquared <= 1e-18)
        return std::hypot(point.x - start.x, point.y - start.y);
    const double cross = std::abs(dx * (start.y - point.y) -
                                  (start.x - point.x) * dy);
    return cross / std::sqrt(lengthSquared);
}

Point midpoint(Point a, Point b) noexcept {
    return {(a.x + b.x) * 0.5, (a.y + b.y) * 0.5};
}

class MemoryGeometrySink final : public IDWriteGeometrySink {
public:
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) noexcept override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(ID2D1SimplifiedGeometrySink)) {
            *object = static_cast<IDWriteGeometrySink*>(this);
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

    void STDMETHODCALLTYPE SetFillMode(D2D1_FILL_MODE fillMode) noexcept override {
        if (fillMode != D2D1_FILL_MODE_ALTERNATE &&
            fillMode != D2D1_FILL_MODE_WINDING) {
            status_ = HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        }
    }

    void STDMETHODCALLTYPE SetSegmentFlags(D2D1_PATH_SEGMENT vertexFlags) noexcept override {
        if (vertexFlags != D2D1_PATH_SEGMENT_NONE &&
            vertexFlags != D2D1_PATH_SEGMENT_FORCE_ROUND_LINE_JOIN) {
            status_ = HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
        }
    }

    void STDMETHODCALLTYPE BeginFigure(
        D2D1_POINT_2F startPoint,
        D2D1_FIGURE_BEGIN figureBegin) noexcept override {
        if (FAILED(status_)) return;
        if (figureBegin != D2D1_FIGURE_BEGIN_FILLED) {
            status_ = HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
            return;
        }
        if (active_ || figures_.size() >= kMaxOutlineFigures) {
            status_ = active_ ? E_UNEXPECTED : HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
            return;
        }
        if (!std::isfinite(startPoint.x) || !std::isfinite(startPoint.y)) {
            status_ = HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            return;
        }

        try {
            currentFigure_ = Figure{};
            // DirectWrite outline coordinates are Y-up; FixedPage is Y-down.
            currentPoint_ = {startPoint.x, -static_cast<double>(startPoint.y)};
            startPoint_ = currentPoint_;
            currentFigure_.points.push_back(currentPoint_);
            active_ = true;
            ++pointCount_;
        } catch (const std::bad_alloc&) {
            status_ = E_OUTOFMEMORY;
        } catch (...) {
            status_ = E_FAIL;
        }
    }

    void STDMETHODCALLTYPE AddLines(
        const D2D1_POINT_2F* points,
        UINT pointsCount) noexcept override {
        if (FAILED(status_)) return;
        if (!active_ || (!points && pointsCount != 0)) {
            status_ = E_UNEXPECTED;
            return;
        }

        for (UINT i = 0; i < pointsCount; ++i) {
            if (!appendDirectWritePoint(points[i])) return;
        }
    }

    void STDMETHODCALLTYPE AddBeziers(
        const D2D1_BEZIER_SEGMENT* beziers,
        UINT beziersCount) noexcept override {
        if (FAILED(status_)) return;
        if (!active_ || (!beziers && beziersCount != 0)) {
            status_ = E_UNEXPECTED;
            return;
        }

        for (UINT i = 0; i < beziersCount; ++i) {
            const Point p1{beziers[i].point1.x, -static_cast<double>(beziers[i].point1.y)};
            const Point p2{beziers[i].point2.x, -static_cast<double>(beziers[i].point2.y)};
            const Point p3{beziers[i].point3.x, -static_cast<double>(beziers[i].point3.y)};
            if (!flattenBezier(currentPoint_, p1, p2, p3, 0)) return;
        }
    }

    void STDMETHODCALLTYPE EndFigure(D2D1_FIGURE_END figureEnd) noexcept override {
        if (FAILED(status_)) return;
        if (!active_) {
            status_ = E_UNEXPECTED;
            return;
        }
        if (figureEnd != D2D1_FIGURE_END_CLOSED) {
            status_ = HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
            active_ = false;
            return;
        }
        if (currentFigure_.points.size() < 3) {
            status_ = HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            active_ = false;
            return;
        }

        const Point last = currentFigure_.points.back();
        if (std::hypot(last.x - startPoint_.x, last.y - startPoint_.y) > 1e-7) {
            if (!appendPoint(startPoint_)) {
                active_ = false;
                return;
            }
        }
        currentFigure_.closed = true;
        try {
            figures_.push_back(std::move(currentFigure_));
        } catch (const std::bad_alloc&) {
            status_ = E_OUTOFMEMORY;
        } catch (...) {
            status_ = E_FAIL;
        }
        active_ = false;
    }

    HRESULT STDMETHODCALLTYPE Close() noexcept override {
        if (active_ && SUCCEEDED(status_)) status_ = E_UNEXPECTED;
        return status_;
    }

    HRESULT status() const noexcept { return status_; }
    std::vector<Figure> takeFigures() noexcept { return std::move(figures_); }

private:
    ~MemoryGeometrySink() = default;

    bool appendDirectWritePoint(D2D1_POINT_2F point) noexcept {
        return appendPoint({point.x, -static_cast<double>(point.y)});
    }

    bool appendPoint(Point point) noexcept {
        if (FAILED(status_)) return false;
        if (!active_ || !std::isfinite(point.x) || !std::isfinite(point.y)) {
            status_ = HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            return false;
        }
        if (pointCount_ >= kMaxOutlinePoints) {
            status_ = HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
            return false;
        }
        try {
            currentFigure_.points.push_back(point);
            currentPoint_ = point;
            ++pointCount_;
            return true;
        } catch (const std::bad_alloc&) {
            status_ = E_OUTOFMEMORY;
            return false;
        } catch (...) {
            status_ = E_FAIL;
            return false;
        }
    }

    bool flattenBezier(Point p0, Point p1, Point p2, Point p3,
                       unsigned depth) noexcept {
        if (FAILED(status_)) return false;
        const double firstControlDistance = distanceFromLine(p1, p0, p3);
        const double secondControlDistance = distanceFromLine(p2, p0, p3);
        const double flatness = firstControlDistance > secondControlDistance
            ? firstControlDistance
            : secondControlDistance;
        if (flatness <= kOutlineToleranceDip)
            return appendPoint(p3);
        if (depth >= kMaxBezierDepth) {
            status_ = HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
            return false;
        }

        const Point p01 = midpoint(p0, p1);
        const Point p12 = midpoint(p1, p2);
        const Point p23 = midpoint(p2, p3);
        const Point p012 = midpoint(p01, p12);
        const Point p123 = midpoint(p12, p23);
        const Point p0123 = midpoint(p012, p123);
        return flattenBezier(p0, p01, p012, p0123, depth + 1) &&
               flattenBezier(p0123, p123, p23, p3, depth + 1);
    }

    volatile LONG references_{1};
    HRESULT status_{S_OK};
    bool active_{false};
    Point currentPoint_{};
    Point startPoint_{};
    std::size_t pointCount_{0};
    Figure currentFigure_{};
    std::vector<Figure> figures_;
};

} // namespace

HRESULT buildXpsGlyphRun(
    IDWriteFontFace* fontFace,
    const std::wstring& unicodeString,
    const std::wstring& indices,
    FLOAT fontRenderingEmSize,
    XpsGlyphRun& run,
    bool isRightToLeft) noexcept {
    run = XpsGlyphRun{};
    if (!fontFace || !std::isfinite(fontRenderingEmSize) ||
        fontRenderingEmSize <= 0.0f || fontRenderingEmSize > 4096.0f) {
        return E_INVALIDARG;
    }

    try {
        std::vector<UINT32> codePoints;
        if (!splitBmpUnicodeString(unicodeString, codePoints))
            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);

        const UINT32 glyphCountLimit = fontFace->GetGlyphCount();
        if (glyphCountLimit == 0) return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);

        std::vector<UINT16> cmapGlyphs(codePoints.size());
        HRESULT hr = fontFace->GetGlyphIndices(
            codePoints.data(),
            static_cast<UINT32>(codePoints.size()),
            cmapGlyphs.data());
        if (FAILED(hr)) return hr;
        DWRITE_FONT_METRICS fontMetrics{};
        fontFace->GetMetrics(&fontMetrics);
        if (fontMetrics.designUnitsPerEm == 0)
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);

        std::vector<UINT16> selectedGlyphs;
        std::vector<bool> hasAdvance;
        std::vector<double> advanceHundredthsEm;
        std::vector<double> uOffsetHundredthsEm;
        std::vector<double> vOffsetHundredthsEm;
        selectedGlyphs.reserve(codePoints.size());
        hasAdvance.reserve(codePoints.size());
        advanceHundredthsEm.reserve(codePoints.size());
        uOffsetHundredthsEm.reserve(codePoints.size());
        vOffsetHundredthsEm.reserve(codePoints.size());

        if (indices.empty()) {
            if (isRightToLeft)
                return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);

            for (UINT16 glyph : cmapGlyphs) {
                if (glyph == 0 || glyph >= glyphCountLimit)
                    return HRESULT_FROM_WIN32(ERROR_NOT_FOUND);
            }
            selectedGlyphs = std::move(cmapGlyphs);
            hasAdvance.assign(selectedGlyphs.size(), false);
            advanceHundredthsEm.assign(selectedGlyphs.size(), 0.0);
            uOffsetHundredthsEm.assign(selectedGlyphs.size(), 0.0);
            vOffsetHundredthsEm.assign(selectedGlyphs.size(), 0.0);
        } else {
            std::size_t start = 0;
            std::size_t consumedCodeUnits = 0;
            UINT32 remainingClusterGlyphs = 0;
            while (start <= indices.size()) {
                const std::size_t separator = indices.find(L';', start);
                const std::size_t length = separator == std::wstring::npos
                    ? indices.size() - start
                    : separator - start;
                const std::wstring_view entry(indices.data() + start, length);

                bool hasClusterMapping = false;
                UINT32 clusterCodeUnits = 1;
                UINT32 clusterGlyphs = 1;
                bool hasGlyphIndex = false;
                UINT16 glyphIndex = 0;
                bool hasExplicitAdvance = false;
                double advance = 0.0, u = 0.0, v = 0.0;
                if (!parseGlyphMapping(entry, hasClusterMapping,
                                       clusterCodeUnits, clusterGlyphs,
                                       hasGlyphIndex, glyphIndex,
                                       hasExplicitAdvance, advance, u, v)) {
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                }

                if (selectedGlyphs.size() >= kMaxGlyphsPerRun)
                    return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
                if (isRightToLeft && !hasGlyphIndex) {
                    // The plotter renderer does not run an OpenType shaping
                    // engine. Require the exact shaped glyph IDs from XPS for
                    // every RTL glyph; do not silently fall back to cmap.
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                }

                std::size_t cmapIndex = consumedCodeUnits;
                if (hasClusterMapping) {
                    if (remainingClusterGlyphs != 0 ||
                        clusterCodeUnits > codePoints.size() - consumedCodeUnits) {
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    }
                    if ((clusterCodeUnits != 1 || clusterGlyphs != 1) &&
                        !hasGlyphIndex) {
                        // Contextual/ligature clusters must carry explicit glyph
                        // indices from the XPS producer; cmap substitution is not
                        // a valid way to guess Arabic/Persian shaping.
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    consumedCodeUnits += clusterCodeUnits;
                    remainingClusterGlyphs = clusterGlyphs - 1;
                } else if (remainingClusterGlyphs != 0) {
                    if (!hasGlyphIndex)
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    --remainingClusterGlyphs;
                    cmapIndex = codePoints.size();
                } else {
                    if (consumedCodeUnits >= codePoints.size())
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    cmapIndex = consumedCodeUnits;
                    ++consumedCodeUnits;
                }

                if (!hasGlyphIndex && cmapIndex >= cmapGlyphs.size())
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                const UINT16 resolvedGlyph = hasGlyphIndex
                    ? glyphIndex
                    : cmapGlyphs[cmapIndex];
                if (resolvedGlyph == 0 || resolvedGlyph >= glyphCountLimit)
                    return HRESULT_FROM_WIN32(ERROR_NOT_FOUND);

                selectedGlyphs.push_back(resolvedGlyph);
                hasAdvance.push_back(hasExplicitAdvance);
                advanceHundredthsEm.push_back(advance);
                uOffsetHundredthsEm.push_back(u);
                vOffsetHundredthsEm.push_back(v);

                if (separator == std::wstring::npos) break;
                start = separator + 1;
            }
            if (remainingClusterGlyphs != 0 || consumedCodeUnits != codePoints.size())
                return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        }

        std::vector<DWRITE_GLYPH_METRICS> designMetrics(selectedGlyphs.size());
        hr = fontFace->GetDesignGlyphMetrics(
            selectedGlyphs.data(),
            static_cast<UINT32>(selectedGlyphs.size()),
            designMetrics.data(),
            FALSE);
        if (FAILED(hr)) return hr;

        run.glyphIndices.reserve(selectedGlyphs.size());
        run.advancesDip.reserve(selectedGlyphs.size());
        run.offsetsDip.reserve(selectedGlyphs.size());
        for (std::size_t i = 0; i < selectedGlyphs.size(); ++i) {
            const double advance = hasAdvance[i]
                ? advanceHundredthsEm[i] * static_cast<double>(fontRenderingEmSize) / 100.0
                : static_cast<double>(designMetrics[i].advanceWidth) *
                  static_cast<double>(fontRenderingEmSize) /
                  static_cast<double>(fontMetrics.designUnitsPerEm);
            const double u = uOffsetHundredthsEm[i] *
                static_cast<double>(fontRenderingEmSize) / 100.0;
            const double v = vOffsetHundredthsEm[i] *
                static_cast<double>(fontRenderingEmSize) / 100.0;

            if (!std::isfinite(advance) || advance < 0.0 ||
                !std::isfinite(u) || !std::isfinite(v) ||
                advance > 100000.0 || std::abs(u) > 100000.0 ||
                std::abs(v) > 100000.0) {
                return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            }

            run.glyphIndices.push_back(selectedGlyphs[i]);
            run.advancesDip.push_back(static_cast<FLOAT>(advance));
            run.offsetsDip.push_back({
                static_cast<FLOAT>(u),
                static_cast<FLOAT>(v)
            });
        }
        run.isRightToLeft = isRightToLeft;
        return S_OK;
    } catch (const std::bad_alloc&) {
        run = XpsGlyphRun{};
        return E_OUTOFMEMORY;
    } catch (...) {
        run = XpsGlyphRun{};
        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    }
}

HRESULT renderXpsGlyphRunOutline(
    IDWriteFontFace* fontFace,
    const XpsGlyphRun& run,
    FLOAT fontRenderingEmSize,
    std::vector<Figure>& figures) noexcept {
    figures.clear();
    if (!fontFace || run.glyphIndices.empty() ||
        run.glyphIndices.size() != run.advancesDip.size() ||
        run.glyphIndices.size() != run.offsetsDip.size() ||
        run.glyphIndices.size() > kMaxGlyphsPerRun ||
        !std::isfinite(fontRenderingEmSize) ||
        fontRenderingEmSize <= 0.0f || fontRenderingEmSize > 4096.0f) {
        return E_INVALIDARG;
    }

    auto* rawSink = new (std::nothrow) MemoryGeometrySink();
    if (!rawSink) return E_OUTOFMEMORY;
    ComPtr<MemoryGeometrySink> sink;
    sink.Attach(rawSink);

    const HRESULT outlineHr = fontFace->GetGlyphRunOutline(
        fontRenderingEmSize,
        run.glyphIndices.data(),
        run.advancesDip.data(),
        run.offsetsDip.data(),
        static_cast<UINT32>(run.glyphIndices.size()),
        FALSE,
        run.isRightToLeft ? TRUE : FALSE,
        sink.Get());
    if (FAILED(outlineHr)) return outlineHr;

    const HRESULT closeHr = sink->Close();
    if (FAILED(closeHr)) return closeHr;
    if (FAILED(sink->status())) return sink->status();

    figures = sink->takeFigures();
    for (const auto& figure : figures) {
        if (!figure.closed || figure.points.size() < 3)
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    }
    if (figures.empty())
        return HRESULT_FROM_WIN32(ERROR_NOT_FOUND);
    return S_OK;
}

} // namespace hosaco::xps
