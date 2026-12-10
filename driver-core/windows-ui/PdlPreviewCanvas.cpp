#include "PdlPreviewCanvas.hpp"
#include "../src/HosacoPdlDecoder.hpp"
#include "../src/HosacoProtocol.hpp"
#include "resource.h"

#include <algorithm>
#include <cmath>
#include <cwchar>
#include <memory>

namespace hosaco::ui {
namespace {

constexpr UINT_PTR kLivePreviewTimer = 630;
constexpr UINT kLivePreviewIntervalMs = 150;

struct CanvasState {
    PdlPreview preview;
    double mediaWidthMm = 63.0;
    double mediaLengthMm = 100.0;
    std::wstring error;
    std::wstring lastSummary;
    bool externalPayload = false;
};

std::string BuildMediaBoundary(double widthMm, double lengthMm) {
    JobBuilder job(40.0, OriginMode::CurrentHeadRelative);
    job.begin();
    job.moveTo({0.0, 0.0});
    job.lineTo({widthMm, 0.0});
    job.lineTo({widthMm, lengthMm});
    job.lineTo({0.0, lengthMm});
    job.lineTo({0.0, 0.0});
    job.end();
    return job.command();
}

bool ReadLiveMedia(HWND hwnd, double& widthMm, double& lengthMm, std::wstring& summary) {
    const HWND parent = GetParent(hwnd);
    const HWND media = parent ? GetDlgItem(parent, IDC_MEDIA_CURRENT) : nullptr;
    if (!media) return false;
    wchar_t text[128]{};
    if (GetWindowTextW(media, text, static_cast<int>(std::size(text))) <= 0) return false;
    summary = text;
    double width = 0.0;
    double length = 0.0;
    const wchar_t* separator = wcspbrk(text, L"xX\x00D7");
    if (!separator || swscanf_s(text, L"%lf", &width) != 1 ||
        swscanf_s(separator + 1, L"%lf", &length) != 1) return false;
    if (!std::isfinite(width) || !std::isfinite(length) || width <= 0.0 || length <= 0.0)
        return false;
    widthMm = width;
    lengthMm = length;
    return true;
}

void RefreshLiveMedia(HWND hwnd, CanvasState& state, bool force) {
    double width = 0.0;
    double length = 0.0;
    std::wstring summary;
    if (!ReadLiveMedia(hwnd, width, length, summary)) return;
    if (!force && summary == state.lastSummary) return;
    state.lastSummary = summary;
    state.mediaWidthMm = width;
    state.mediaLengthMm = length;
    state.error.clear();
    try {
        state.preview = decodePdlPreview(BuildMediaBoundary(width, length));
    } catch (...) {
        state.preview = {};
        state.error = L"Preview geometry could not be generated.";
    }
    InvalidateRect(hwnd, nullptr, FALSE);
}

void PaintCanvas(HWND hwnd, HDC dc, const CanvasState* state) {
    RECT client{};
    GetClientRect(hwnd, &client);
    FillRect(dc, &client, reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1));
    if (!state || state->mediaWidthMm <= 0.0 || state->mediaLengthMm <= 0.0) return;

    constexpr int padding = 16;
    RECT sheet{client.left + padding, client.top + 24,
               client.right - padding, client.bottom - padding};
    const double availableWidth = static_cast<double>(std::max<LONG>(1, sheet.right - sheet.left));
    const double availableHeight = static_cast<double>(std::max<LONG>(1, sheet.bottom - sheet.top));
    const double scale = std::min(availableWidth / state->mediaWidthMm,
                                  availableHeight / state->mediaLengthMm);
    const int renderedWidth = std::max(1, static_cast<int>(std::lround(state->mediaWidthMm * scale)));
    const int renderedHeight = std::max(1, static_cast<int>(std::lround(state->mediaLengthMm * scale)));
    sheet.left += (static_cast<int>(availableWidth) - renderedWidth) / 2;
    sheet.top += (static_cast<int>(availableHeight) - renderedHeight) / 2;
    sheet.right = sheet.left + renderedWidth;
    sheet.bottom = sheet.top + renderedHeight;

    HBRUSH sheetBrush = CreateSolidBrush(RGB(252, 252, 250));
    FillRect(dc, &sheet, sheetBrush);
    DeleteObject(sheetBrush);
    FrameRect(dc, &sheet, reinterpret_cast<HBRUSH>(GetStockObject(GRAY_BRUSH)));

    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(44, 55, 68));
    wchar_t dimensions[96]{};
    _snwprintf_s(dimensions, std::size(dimensions), _TRUNCATE,
                 L"X %.1f mm  |  Y %.1f mm", state->mediaWidthMm, state->mediaLengthMm);
    TextOutW(dc, client.left + 8, client.top + 4, dimensions,
             static_cast<int>(wcslen(dimensions)));

    if (!state->error.empty()) {
        SetTextColor(dc, RGB(170, 35, 35));
        DrawTextW(dc, state->error.c_str(), -1, &sheet,
                  DT_CENTER | DT_VCENTER | DT_WORDBREAK | DT_NOPREFIX);
        return;
    }

    HPEN travelPen = CreatePen(PS_DOT, 1, RGB(150, 160, 170));
    HPEN drawPen = CreatePen(PS_SOLID, 2, RGB(20, 68, 112));
    HPEN warningPen = CreatePen(PS_SOLID, 2, RGB(190, 45, 35));
    for (const auto& segment : state->preview.segments) {
        const auto mapX = [&](double x) { return sheet.left + static_cast<int>(std::lround(x * scale)); };
        const auto mapY = [&](double y) { return sheet.top + static_cast<int>(std::lround(y * scale)); };
        const bool outside = segment.from.x < 0.0 || segment.from.y < 0.0 ||
            segment.to.x < 0.0 || segment.to.y < 0.0 ||
            segment.from.x > state->mediaWidthMm || segment.to.x > state->mediaWidthMm ||
            segment.from.y > state->mediaLengthMm || segment.to.y > state->mediaLengthMm;
        HGDIOBJ oldPen = SelectObject(dc, outside ? warningPen : (segment.penDown ? drawPen : travelPen));
        MoveToEx(dc, mapX(segment.from.x), mapY(segment.from.y), nullptr);
        LineTo(dc, mapX(segment.to.x), mapY(segment.to.y));
        SelectObject(dc, oldPen);
    }
    DeleteObject(travelPen);
    DeleteObject(drawPen);
    DeleteObject(warningPen);
}

LRESULT CALLBACK CanvasProc(HWND hwnd, UINT message, WPARAM wParam, LPARAM lParam) {
    auto* state = reinterpret_cast<CanvasState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    switch (message) {
    case WM_NCCREATE: {
        auto created = std::make_unique<CanvasState>();
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(created.get()));
        created.release();
        return TRUE;
    }
    case WM_CREATE:
        SetTimer(hwnd, kLivePreviewTimer, kLivePreviewIntervalMs, nullptr);
        return 0;
    case WM_NCDESTROY:
        KillTimer(hwnd, kLivePreviewTimer);
        delete state;
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
        return 0;
    case WM_TIMER:
        if (state && wParam == kLivePreviewTimer && !state->externalPayload)
            RefreshLiveMedia(hwnd, *state, false);
        return 0;
    case kPdlPreviewRefreshMessage:
        if (state && !state->externalPayload) RefreshLiveMedia(hwnd, *state, true);
        return 0;
    case WM_ERASEBKGND:
        return 1;
    case WM_SIZE:
        InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
    case WM_PAINT: {
        PAINTSTRUCT paint{};
        HDC dc = BeginPaint(hwnd, &paint);
        PaintCanvas(hwnd, dc, state);
        EndPaint(hwnd, &paint);
        return 0;
    }
    default:
        return DefWindowProcW(hwnd, message, wParam, lParam);
    }
}

} // namespace

bool RegisterPdlPreviewCanvas(HINSTANCE instance) noexcept {
    if (!instance) {
        SetLastError(ERROR_INVALID_HANDLE);
        return false;
    }

    WNDCLASSEXW windowClass{sizeof(windowClass)};
    // Keep this class local to the OEM UI module. During driver upgrades Windows can
    // load content-versioned OEM UI DLLs side-by-side; a global class name can let
    // an older module's registration block the current module's window procedure.
    windowClass.style = CS_HREDRAW | CS_VREDRAW | CS_DBLCLKS;
    windowClass.lpfnWndProc = CanvasProc;
    windowClass.hInstance = instance;
    windowClass.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    windowClass.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
    windowClass.lpszClassName = kPdlPreviewCanvasClass;

    const ATOM atom = RegisterClassExW(&windowClass);
    if (atom != 0) return true;

    const DWORD error = GetLastError();
    if (error != ERROR_CLASS_ALREADY_EXISTS) return false;

    // Query the application-local class using this DLL's instance. GetClassInfoEx
    // does not populate WNDCLASSEX::hInstance, so the callback is the ownership check.
    WNDCLASSEXW existing{sizeof(existing)};
    if (!GetClassInfoExW(instance, kPdlPreviewCanvasClass, &existing)) return false;
    const bool ownedByThisModule = existing.lpfnWndProc == CanvasProc;
    if (!ownedByThisModule) SetLastError(ERROR_CLASS_ALREADY_EXISTS);
    return ownedByThisModule;
}

bool SetPdlPreview(HWND hwnd, const std::string& pdl,
                   double mediaWidthMm, double mediaLengthMm) noexcept {
    if (!IsWindow(hwnd) || !std::isfinite(mediaWidthMm) || !std::isfinite(mediaLengthMm) ||
        mediaWidthMm <= 0.0 || mediaLengthMm <= 0.0) return false;
    auto* state = reinterpret_cast<CanvasState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (!state) return false;
    state->externalPayload = true;
    state->mediaWidthMm = mediaWidthMm;
    state->mediaLengthMm = mediaLengthMm;
    state->error.clear();
    try {
        state->preview = decodePdlPreview(pdl);
        if (!state->preview.completed)
            state->error = L"Preview data is incomplete; sending is blocked.";
        if (state->preview.bounds.valid &&
            (state->preview.bounds.minX < 0.0 || state->preview.bounds.minY < 0.0 ||
             state->preview.bounds.maxX > mediaWidthMm ||
             state->preview.bounds.maxY > mediaLengthMm))
            state->error = L"Artwork exceeds the selected media bounds; sending is blocked.";
    } catch (...) {
        state->preview = {};
        state->error = L"Preview data could not be decoded; sending is blocked.";
    }
    InvalidateRect(hwnd, nullptr, FALSE);
    UpdateWindow(hwnd);
    return state->error.empty();
}

} // namespace hosaco::ui
