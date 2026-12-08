#include "PdlPreviewCanvas.hpp"
#include "../src/HosacoPdlDecoder.hpp"

#include <algorithm>
#include <cmath>
#include <memory>
#include <string>

namespace hosaco::ui {
namespace {

struct CanvasState {
    PdlPreview preview;
    double mediaWidthMm = 63.0;
    double mediaLengthMm = 100.0;
    std::wstring error;
};

void PaintCanvas(HWND hwnd, HDC dc, const CanvasState* state) {
    RECT client{};
    GetClientRect(hwnd, &client);
    FillRect(dc, &client, reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1));

    constexpr int padding = 14;
    RECT sheet{client.left + padding, client.top + padding,
               client.right - padding, client.bottom - padding};
    if (!state || state->mediaWidthMm <= 0.0 || state->mediaLengthMm <= 0.0) return;

    const double availableWidth = std::max(1L, sheet.right - sheet.left);
    const double availableHeight = std::max(1L, sheet.bottom - sheet.top);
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
    SetTextColor(dc, RGB(70, 78, 88));
    wchar_t dimensions[96]{};
    _snwprintf_s(dimensions, _countof(dimensions), _TRUNCATE, L"X %.1f mm  |  Y %.1f mm",
                 state->mediaWidthMm, state->mediaLengthMm);
    TextOutW(dc, client.left + 8, client.top + 2, dimensions,
             static_cast<int>(wcslen(dimensions)));

    if (!state->error.empty()) {
        SetTextColor(dc, RGB(170, 35, 35));
        DrawTextW(dc, state->error.c_str(), -1, &sheet,
                  DT_CENTER | DT_VCENTER | DT_WORDBREAK | DT_NOPREFIX);
        return;
    }

    HPEN travelPen = CreatePen(PS_DOT, 1, RGB(150, 160, 170));
    HPEN drawPen = CreatePen(PS_SOLID, 2, RGB(20, 68, 112));
    for (const auto& segment : state->preview.segments) {
        const auto mapX = [&](double x) {
            return sheet.left + static_cast<int>(std::lround(x * scale));
        };
        const auto mapY = [&](double y) {
            return sheet.top + static_cast<int>(std::lround(y * scale));
        };
        HGDIOBJ oldPen = SelectObject(dc, segment.penDown ? drawPen : travelPen);
        MoveToEx(dc, mapX(segment.from.x), mapY(segment.from.y), nullptr);
        LineTo(dc, mapX(segment.to.x), mapY(segment.to.y));
        SelectObject(dc, oldPen);
    }
    DeleteObject(travelPen);
    DeleteObject(drawPen);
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
    case WM_NCDESTROY:
        delete state;
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
        return 0;
    case WM_ERASEBKGND:
        return 1;
    case WM_SIZE:
        InvalidateRect(hwnd, nullptr, TRUE);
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
    WNDCLASSEXW existing{sizeof(existing)};
    if (GetClassInfoExW(instance, kPdlPreviewCanvasClass, &existing)) return true;
    WNDCLASSEXW windowClass{sizeof(windowClass)};
    windowClass.style = CS_HREDRAW | CS_VREDRAW;
    windowClass.lpfnWndProc = CanvasProc;
    windowClass.hInstance = instance;
    windowClass.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    windowClass.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
    windowClass.lpszClassName = kPdlPreviewCanvasClass;
    return RegisterClassExW(&windowClass) != 0;
}

bool SetPdlPreview(HWND hwnd, const std::string& pdl,
                   double mediaWidthMm, double mediaLengthMm) noexcept {
    if (!IsWindow(hwnd) || !std::isfinite(mediaWidthMm) || !std::isfinite(mediaLengthMm) ||
        mediaWidthMm <= 0.0 || mediaLengthMm <= 0.0) return false;
    auto* state = reinterpret_cast<CanvasState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (!state) return false;
    state->mediaWidthMm = mediaWidthMm;
    state->mediaLengthMm = mediaLengthMm;
    state->error.clear();
    try {
        state->preview = decodePdlPreview(pdl);
        if (!state->preview.completed)
            state->error = L"Preview data is incomplete; nothing can be sent.";
        if (state->preview.bounds.valid &&
            (state->preview.bounds.minX < 0.0 || state->preview.bounds.minY < 0.0 ||
             state->preview.bounds.maxX > mediaWidthMm ||
             state->preview.bounds.maxY > mediaLengthMm))
            state->error = L"Artwork exceeds the selected media bounds.";
    } catch (...) {
        state->preview = {};
        state->error = L"Preview data could not be decoded.";
    }
    InvalidateRect(hwnd, nullptr, TRUE);
    UpdateWindow(hwnd);
    return state->error.empty();
}

} // namespace hosaco::ui
