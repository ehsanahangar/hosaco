#pragma once

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <string>

namespace hosaco::ui {

constexpr wchar_t kPdlPreviewCanvasClass[] = L"HOSACO.HC630.PdlPreviewCanvas.v1";
constexpr UINT kPdlPreviewRefreshMessage = WM_APP + 630;

// Registers a device-safe preview control. The control only decodes and paints
// captured PDL; it never opens a port or sends controller commands.
bool RegisterPdlPreviewCanvas(HINSTANCE instance) noexcept;

// Replaces the preview payload and repaints immediately. Returns false when
// hwnd is not a HOSACO preview canvas or the payload cannot be decoded.
bool SetPdlPreview(HWND hwnd, const std::string& pdl,
                   double mediaWidthMm, double mediaLengthMm) noexcept;

} // namespace hosaco::ui
