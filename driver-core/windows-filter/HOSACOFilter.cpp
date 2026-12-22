// HOSACO HC-630 XPS render filter (Windows / WDK source)
// This is source code; it must be built with the Windows SDK + WDK on Windows.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <objidl.h>
#include <filterpipeline.h>
#include <xmllite.h>
#include <wrl/client.h>
#include <atomic>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>
#include <limits>
#include <map>
#include <memory>
#include <stdexcept>
#include <cwchar>
#include <cwctype>
#include <new>
#include "../src/HosacoProtocol.hpp"
#include "../src/XpsGeometry.hpp"
#include "../src/XpsJobConverter.hpp"
#include "../src/XpsGlyphRenderer.hpp"
#include "../src/XpsDirectWriteFont.hpp"
#include "XpsFontResourceReader.hpp"

#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "oleaut32.lib")
#pragma comment(lib, "xmllite.lib")

using Microsoft::WRL::ComPtr;

// Unique project CLSID: {C7F7C6B8-3C5A-4B88-9D62-71C8D4EFD5C2}
static const CLSID CLSID_HOSACO_HC630_Filter =
{ 0xc7f7c6b8, 0x3c5a, 0x4b88, { 0x9d, 0x62, 0x71, 0xc8, 0xd4, 0xef, 0xd5, 0xc2 } };

namespace {
std::atomic<long> g_objects{0};
std::atomic<long> g_locks{0};
constexpr size_t kMaxPageMarkup = 32u * 1024u * 1024u;
constexpr size_t kMaxPageFigures = 100000u;
constexpr size_t kMaxPagePoints = 500000u;
constexpr size_t kMaxJobBytes = 128u * 1024u * 1024u;

void Trace(const char* message) noexcept {
    OutputDebugStringA("HOSACO HC-630 filter: ");
    OutputDebugStringA(message ? message : "(null)");
    OutputDebugStringA("\n");

    // OutputDebugString is not retained on ordinary customer PCs. Persist only
    // bounded diagnostic messages (never XPS markup or drawing contents) so an
    // Illustrator/FreeHand job that fails inside the filter can be diagnosed
    // from ProgramData without attaching a debugger to the Print Spooler.
    static SRWLOCK traceLock = SRWLOCK_INIT;
    AcquireSRWLockExclusive(&traceLock);
    try {
        wchar_t programData[MAX_PATH]{};
        const DWORD length = GetEnvironmentVariableW(
            L"ProgramData", programData, static_cast<DWORD>(_countof(programData)));
        if (length > 0 && length < _countof(programData)) {
            const std::wstring root(programData, length);
            const std::wstring hosacoDir = root + L"\\HOSACO";
            const std::wstring deviceDir = hosacoDir + L"\\HC-630";
            const std::wstring logsDir = deviceDir + L"\\Logs";
            CreateDirectoryW(hosacoDir.c_str(), nullptr);
            CreateDirectoryW(deviceDir.c_str(), nullptr);
            CreateDirectoryW(logsDir.c_str(), nullptr);

            const std::wstring logPath = logsDir + L"\\XPSFilter.log";
            HANDLE file = CreateFileW(
                logPath.c_str(),
                FILE_APPEND_DATA | FILE_READ_ATTRIBUTES,
                FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
            if (file != INVALID_HANDLE_VALUE) {
                LARGE_INTEGER currentSize{};
                const bool sizeKnown = GetFileSizeEx(file, &currentSize) != FALSE;
                constexpr LONGLONG kMaximumTraceBytes = 4LL * 1024LL * 1024LL;
                if (!sizeKnown || currentSize.QuadPart < kMaximumTraceBytes) {
                    SYSTEMTIME now{};
                    GetLocalTime(&now);
                    char line[2304]{};
                    const int lineLength = sprintf_s(
                        line, sizeof(line),
                        "%04u-%02u-%02uT%02u:%02u:%02u.%03u PID=%lu TID=%lu %s\r\n",
                        now.wYear, now.wMonth, now.wDay,
                        now.wHour, now.wMinute, now.wSecond, now.wMilliseconds,
                        GetCurrentProcessId(), GetCurrentThreadId(),
                        message ? message : "(null)");
                    if (lineLength > 0) {
                        DWORD written = 0;
                        WriteFile(file, line, static_cast<DWORD>(lineLength), &written, nullptr);
                    }
                }
                CloseHandle(file);
            }
        }
    } catch (...) {
        // Diagnostics must never turn a valid print job into a filter failure.
    }
    ReleaseSRWLockExclusive(&traceLock);
}

// The XPSDrv GDI failure may surface as a generic EndPage error. Encode the
// native filter boundary into a Win32 HRESULT so PrintService Event 824 can
// distinguish initialization, document-part acquisition, XPS parsing, render,
// PDL write and final flush without a debugger attached to spoolsv.
constexpr DWORD kFilterDiagnosticBase = 0x6A00;
HRESULT FilterStageFailure(HRESULT original, unsigned stage, const char* operation) noexcept {
    if (SUCCEEDED(original)) return original;
    char diagnostic[384]{};
    sprintf_s(diagnostic, sizeof(diagnostic),
        "XPS filter stage %u (%s) failed with original HRESULT 0x%08X; reporting diagnostic Win32 code 0x%04X.",
        stage, operation ? operation : "unknown", static_cast<unsigned>(original),
        static_cast<unsigned>(kFilterDiagnosticBase + stage));
    Trace(diagnostic);
    return HRESULT_FROM_WIN32(kFilterDiagnosticBase + stage);
}

std::string Narrow(const wchar_t* text) {
    if (!text || !*text) return {};
    const int needed = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text, -1, nullptr, 0, nullptr, nullptr);
    if (needed <= 1) return {};
    std::string result(static_cast<size_t>(needed), '\0');
    if (!WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text, -1, result.data(), needed, nullptr, nullptr))
        return {};
    result.resize(static_cast<size_t>(needed - 1));
    return result;
}

bool GetAttribute(IXmlReader* reader, const wchar_t* name, std::wstring& value) {
    if (!reader || !name) return false;
    const HRESULT moveHr = reader->MoveToAttributeByName(name, nullptr);
    if (moveHr != S_OK) {
        reader->MoveToElement();
        return false;
    }
    const wchar_t* raw = nullptr;
    UINT length = 0;
    const HRESULT valueHr = reader->GetValue(&raw, &length);
    if (FAILED(valueHr) || raw == nullptr) {
        reader->MoveToElement();
        return false;
    }
    value.assign(raw, length);
    reader->MoveToElement();
    return true;
}

// Read a no-namespace attribute by explicitly enumerating the current element.
// The returned XmlLite pointer is copied before moving the reader again. The
// NUL-terminated length is bounded and compared with GetValue's reported count;
// callers still apply the normal strict XPS attribute validator.
bool GetUnqualifiedAttributeByEnumeration(
    IXmlReader* reader,
    const wchar_t* name,
    std::wstring& value,
    UINT* reportedLengthOut,
    std::size_t* terminatedLengthOut) {
    if (!reader || !name) return false;
    if (reportedLengthOut) *reportedLengthOut = 0;
    if (terminatedLengthOut) *terminatedLengthOut = 0;

    const std::size_t expectedNameLength = std::wcslen(name);
    HRESULT attributeHr = reader->MoveToFirstAttribute();
    if (attributeHr != S_OK) {
        reader->MoveToElement();
        return false;
    }

    constexpr std::size_t kMaximumAttributeCharacters = 64;
    bool found = false;
    bool readFailed = false;

    while (attributeHr == S_OK) {
        const wchar_t* localName = nullptr;
        const wchar_t* namespaceUri = nullptr;
        UINT localNameLength = 0;
        UINT namespaceLength = 0;

        const HRESULT localHr = reader->GetLocalName(&localName, &localNameLength);
        const HRESULT namespaceHr = reader->GetNamespaceUri(&namespaceUri, &namespaceLength);
        if (FAILED(localHr) || FAILED(namespaceHr) || !localName ||
            (!namespaceUri && namespaceLength != 0)) {
            readFailed = true;
            break;
        }

        const bool exactUnqualifiedName =
            namespaceLength == 0 &&
            localNameLength == expectedNameLength &&
            std::equal(localName, localName + localNameLength, name);

        if (exactUnqualifiedName) {
            const wchar_t* raw = nullptr;
            UINT reportedLength = 0;
            const HRESULT valueHr = reader->GetValue(&raw, &reportedLength);
            if (FAILED(valueHr) || !raw) {
                readFailed = true;
                break;
            }

            std::size_t terminatedLength = 0;
            while (terminatedLength <= kMaximumAttributeCharacters &&
                   raw[terminatedLength] != L'\0') {
                ++terminatedLength;
            }
            if (terminatedLength > kMaximumAttributeCharacters) {
                readFailed = true;
                break;
            }

            // XmlLite documents GetValue strings as NUL-terminated. Keep the
            // bounded measured length and retain the separate reported count
            // so a disagreement can be diagnosed without trusting it.
            value.assign(raw, terminatedLength);
            if (reportedLengthOut) *reportedLengthOut = reportedLength;
            if (terminatedLengthOut) *terminatedLengthOut = terminatedLength;
            found = true;
            break;
        }

        attributeHr = reader->MoveToNextAttribute();
    }

    reader->MoveToElement();
    return found && !readFailed && !FAILED(attributeHr);
}

bool ReadRequiredAttribute(IXmlReader* reader, const wchar_t* name, std::string& value) {
    std::wstring wide;
    if (!GetAttribute(reader, name, wide) || wide.empty() ||
        wide.find(L"{") != std::wstring::npos) return false;
    value = Narrow(wide.c_str());
    return !value.empty();
}

bool ParseXpsBoolean(const std::wstring& value, bool& result) {
    if (_wcsicmp(value.c_str(), L"true") == 0 || value == L"1") {
        result = true;
        return true;
    }
    if (_wcsicmp(value.c_str(), L"false") == 0 || value == L"0") {
        result = false;
        return true;
    }
    return false;
}

bool AppendPathFigureSegment(IXmlReader* reader, const std::wstring& name,
                             std::string& data) {
    auto required = [&](const wchar_t* attribute, std::string& value) {
        return ReadRequiredAttribute(reader, attribute, value);
    };
    auto append = [&](const char* command, std::initializer_list<const wchar_t*> attributes) {
        std::string addition = command;
        for (const auto* attribute : attributes) {
            std::string value;
            if (!required(attribute, value)) return false;
            addition += " ";
            addition += value;
        }
        if (addition.size() > kMaxPageMarkup - data.size()) return false;
        data += addition;
        return true;
    };

    if (name == L"LineSegment")
        return append(" L", {L"Point"});
    if (name == L"PolyLineSegment")
        return append(" L", {L"Points"});
    if (name == L"BezierSegment")
        return append(" C", {L"Point1", L"Point2", L"Point3"});
    if (name == L"PolyBezierSegment")
        return append(" C", {L"Points"});
    if (name == L"QuadraticBezierSegment")
        return append(" Q", {L"Point1", L"Point2"});
    if (name == L"PolyQuadraticBezierSegment")
        return append(" Q", {L"Points"});
    if (name == L"ArcSegment") {
        std::string size, rotation, largeArc, sweep, point;
        if (!required(L"Size", size) || !required(L"RotationAngle", rotation) ||
            !required(L"IsLargeArc", largeArc) || !required(L"SweepDirection", sweep) ||
            !required(L"Point", point)) return false;
        std::wstring largeWide, sweepWide;
        if (!GetAttribute(reader, L"IsLargeArc", largeWide) ||
            !GetAttribute(reader, L"SweepDirection", sweepWide)) return false;
        bool isLarge = false;
        if (!ParseXpsBoolean(largeWide, isLarge)) return false;
        const bool clockwise = _wcsicmp(sweepWide.c_str(), L"Clockwise") == 0;
        if (!clockwise && _wcsicmp(sweepWide.c_str(), L"Counterclockwise") != 0) return false;
        const std::string addition = " A " + size + " " + rotation + " " +
            (isLarge ? "1" : "0") + " " + (clockwise ? "1" : "0") + " " + point;
        if (addition.size() > kMaxPageMarkup - data.size()) return false;
        data += addition;
        return true;
    }
    return false;
}

bool HasUnsupportedVisualEffects(IXmlReader* reader, bool isPath) {
    std::wstring value;
    if (GetAttribute(reader, L"OpacityMask", value)) {
        return true;
    }

    if (GetAttribute(reader, L"Opacity", value)) {
        wchar_t* end = nullptr;
        const double opacity = std::wcstod(value.c_str(), &end);
        while (end && *end && std::iswspace(*end)) ++end;
        if (end == value.c_str() || !end || *end != L'\0' ||
            !std::isfinite(opacity) || std::abs(opacity - 1.0) > 1e-9) {
            return true;
        }
    }

    if (isPath && GetAttribute(reader, L"StrokeDashArray", value) && !value.empty()) {
        return true;
    }
    return false;
}

bool IsUnsupportedPropertyElement(const std::wstring& name) {
    return name == L"Canvas.Clip" || name == L"Path.Clip" ||
           name == L"Glyphs.Clip" || name == L"Glyphs.Opacity" ||
           name == L"Glyphs.OpacityMask" || name == L"Glyphs.RenderTransform" ||
           name == L"Glyphs.Fill" ||
           name == L"Canvas.Opacity" || name == L"Path.Opacity" ||
           name == L"Canvas.OpacityMask" || name == L"Path.OpacityMask" ||
           name == L"Canvas.RenderTransform" || name == L"Path.RenderTransform" ||
           name == L"Path.StrokeDashArray";
}

bool ParseFiniteNumber(const std::wstring& text, double& value) {
    if (text.empty() || text.find(L"{") != std::wstring::npos) return false;
    wchar_t* end = nullptr;
    const double parsed = std::wcstod(text.c_str(), &end);
    while (end && *end && std::iswspace(*end)) ++end;
    if (end == text.c_str() || !end || *end != L'\0' || !std::isfinite(parsed))
        return false;
    value = parsed;
    return true;
}

// Temporary, stage-specific HRESULTs for the embedded-Glyphs CI diagnostic.
// These are Win32 HRESULTs in a reserved project range; normal failures retain
// their original HRESULTs. Remove this mapping after the first failing stage is fixed.
constexpr DWORD kGlyphDiagnosticBase = 0x6300;

HRESULT GlyphDiagnosticFailure(unsigned stage, const char* message) noexcept {
    Trace(message);
    return HRESULT_FROM_WIN32(kGlyphDiagnosticBase + stage);
}

HRESULT MapGlyphNotSupported(HRESULT hr, unsigned stage,
                             const char* message) noexcept {
    if (hr == HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED))
        return GlyphDiagnosticFailure(stage, message);
    return hr;
}



bool HasUnsupportedGlyphAttributes(IXmlReader* reader) {
    if (!reader) return true;
    HRESULT hr = reader->MoveToFirstAttribute();
    if (hr == S_FALSE) {
        reader->MoveToElement();
        return false;
    }
    if (FAILED(hr)) {
        reader->MoveToElement();
        return true;
    }

    bool unsupported = false;
    do {
        const wchar_t* local = nullptr;
        const wchar_t* nameSpace = nullptr;
        UINT localLength = 0;
        UINT namespaceLength = 0;
        if (FAILED(reader->GetLocalName(&local, &localLength)) ||
            FAILED(reader->GetNamespaceUri(&nameSpace, &namespaceLength)) ||
            !local || !nameSpace) {
            unsupported = true;
            break;
        }

        const std::wstring localName(local, localLength);
        const std::wstring namespaceName(nameSpace, namespaceLength);
        bool allowed = false;
        if (namespaceName.empty()) {
            allowed = localName == L"FontUri" ||
                      localName == L"FontRenderingEmSize" ||
                      localName == L"OriginX" ||
                      localName == L"OriginY" ||
                      localName == L"UnicodeString" ||
                      localName == L"Indices" ||
                      localName == L"BidiLevel" ||
                      localName == L"IsSideways" ||
                      localName == L"StyleSimulations" ||
                      localName == L"Fill" ||
                      localName == L"Opacity" ||
                      localName == L"OpacityMask" ||
                      localName == L"Clip" ||
                      localName == L"RenderTransform";
        } else if (namespaceName == L"http://www.w3.org/XML/1998/namespace") {
            allowed = localName == L"lang";
        }
        if (!allowed) unsupported = true;

        hr = reader->MoveToNextAttribute();
    } while (hr == S_OK);

    reader->MoveToElement();
    return unsupported || FAILED(hr);
}

double ParsePositive(const std::wstring& s) {
    wchar_t* end = nullptr;
    const double value = wcstod(s.c_str(), &end);
    while (end && *end && std::iswspace(*end)) ++end;
    if (end == s.c_str() || !end || *end != L'\0' || !std::isfinite(value) || value <= 0.0)
        throw std::runtime_error("Invalid FixedPage dimension");
    return value;
}

hosaco::xps::Matrix Multiply(const hosaco::xps::Matrix& a, const hosaco::xps::Matrix& b) {
    // Column-vector affine transform: apply a after b.
    hosaco::xps::Matrix r;
    r.m11 = a.m11 * b.m11 + a.m21 * b.m12;
    r.m21 = a.m11 * b.m21 + a.m21 * b.m22;
    r.dx  = a.m11 * b.dx  + a.m21 * b.dy  + a.dx;
    r.m12 = a.m12 * b.m11 + a.m22 * b.m12;
    r.m22 = a.m12 * b.m21 + a.m22 * b.m22;
    r.dy  = a.m12 * b.dx  + a.m22 * b.dy  + a.dy;
    return r;
}

HRESULT ReadMarkup(IPrintReadStream* stream, std::string& markup) {
    if (!stream) return E_POINTER;
    std::vector<char> buffer(64 * 1024);
    BOOL eof = FALSE;
    do {
        ULONG got = 0;
        HRESULT hr = stream->ReadBytes(reinterpret_cast<BYTE*>(buffer.data()), static_cast<ULONG>(buffer.size()), &got, &eof);
        if (FAILED(hr)) return hr;
        if (got) {
            if (got > buffer.size()) return E_UNEXPECTED;
            if (markup.size() + got > kMaxPageMarkup) return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
            markup.append(buffer.data(), got);
        }
        if (!got && !eof) return E_FAIL;
    } while (!eof);
    return markup.empty() ? E_FAIL : S_OK;
}

HRESULT MakeMemoryStream(const std::string& bytes, ComPtr<IStream>& stream) {
    HRESULT hr = CreateStreamOnHGlobal(nullptr, TRUE, stream.GetAddressOf());
    if (FAILED(hr)) return hr;
    ULONG written = 0;
    hr = stream->Write(bytes.data(), static_cast<ULONG>(bytes.size()), &written);
    if (FAILED(hr)) return hr;
    if (written != bytes.size()) return STG_E_WRITEFAULT;
    LARGE_INTEGER zero{};
    return stream->Seek(zero, STREAM_SEEK_SET, nullptr);
}


bool ReadConfiguredDefaultMirror() noexcept {
    // ProgramData\\HOSACO\\HC-630\\settings.ini is writable by standard users
    // through the ACL created by the Add-only installer. Missing configuration
    // defaults to normal, unmirrored output.
    try {
        wchar_t programData[MAX_PATH + 1]{};
        const DWORD length = GetEnvironmentVariableW(L"ProgramData", programData, MAX_PATH);
        if (!length || length >= MAX_PATH) return false;
        std::wstring settingsPath(programData, length);
        settingsPath += L"\\HOSACO\\HC-630\\settings.ini";
        HANDLE file = CreateFileW(settingsPath.c_str(), GENERIC_READ,
            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
            OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (file == INVALID_HANDLE_VALUE) return false;
        LARGE_INTEGER size{};
        if (!GetFileSizeEx(file, &size) || size.QuadPart <= 0 || size.QuadPart > 8192) {
            CloseHandle(file);
            return false;
        }
        std::vector<char> bytes(static_cast<size_t>(size.QuadPart) + 1, '\0');
        DWORD read = 0;
        const BOOL ok = ReadFile(file, bytes.data(), static_cast<DWORD>(size.QuadPart), &read, nullptr);
        CloseHandle(file);
        if (!ok) return false;
        const std::string contents(bytes.data(), read);
        const auto section = contents.find("[Print]");
        if (section == std::string::npos) return false;
        auto cursor = contents.find('\n', section);
        if (cursor == std::string::npos) return false;
        ++cursor;
        while (cursor < contents.size()) {
            const auto end = contents.find('\n', cursor);
            std::string line = contents.substr(cursor, end == std::string::npos ? std::string::npos : end - cursor);
            const auto first = line.find_first_not_of(" \t\r");
            if (first != std::string::npos) {
                line.erase(0, first);
                const auto last = line.find_last_not_of(" \t\r");
                line.erase(last + 1);
                if (line.size() >= 12 && line.compare(0, 12, "MirrorWidth=") == 0) {
                    const auto value = line.substr(12);
                    return value != "0" && value != "false" && value != "FALSE";
                }
                if (!line.empty() && line.front() == '[') break;
            }
            if (end == std::string::npos) break;
            cursor = end + 1;
        }
        return false;
    } catch (...) {
        return false;
    }
}

HRESULT ReadPageJobSettingsStream(IPrintReadStream* input, bool& specified,
                                 hosaco::xps::PageOptions& settings) {
    specified = false;
    if (!input) return S_FALSE;

    HRESULT hr = S_OK;
    std::string markup;
    hr = ReadMarkup(input, markup);
    if (FAILED(hr)) return hr;

    ComPtr<IStream> memory;
    hr = MakeMemoryStream(markup, memory);
    if (FAILED(hr)) return hr;

    ComPtr<IXmlReader> reader;
    hr = CreateXmlReader(__uuidof(IXmlReader),
                         reinterpret_cast<void**>(reader.GetAddressOf()), nullptr);
    if (FAILED(hr)) return hr;
    hr = reader->SetProperty(XmlReaderProperty_DtdProcessing, DtdProcessing_Prohibit);
    if (FAILED(hr)) return hr;
    hr = reader->SetInput(memory.Get());
    if (FAILED(hr)) return hr;

    bool inHOSACOFeature = false;
    bool inParameterInit = false;
    bool privateWidthSpecified = false;
    bool privateLengthSpecified = false;
    std::map<std::wstring, std::wstring> parameterValues;
    std::vector<std::pair<std::wstring, std::wstring>> privateParameterReferences;
    std::wstring propertyName;
    std::wstring parameterName;
    auto applyPrivateProperty = [&](const std::wstring& name, const std::wstring& text) -> HRESULT {
        wchar_t* valueEnd = nullptr;
        const long parsed = wcstol(text.c_str(), &valueEnd, 10);
        if (valueEnd == text.c_str() || !valueEnd || *valueEnd != L'\0')
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);

        if (name == L"MediaWidthMm") {
            settings.mediaWidthMm = static_cast<double>(parsed);
            privateWidthSpecified = true;
        } else if (name == L"MediaLengthMm") {
            settings.mediaLengthMm = static_cast<double>(parsed);
            privateLengthSpecified = true;
        } else if (name == L"MarginMm") settings.marginMm = static_cast<double>(parsed);
        else if (name == L"OffsetXmm") settings.offsetXmm = static_cast<double>(parsed);
        else if (name == L"OffsetYmm") settings.offsetYmm = static_cast<double>(parsed);
        else if (name == L"RotationDegrees") settings.rotationDegrees = static_cast<unsigned>(std::max<long>(0, parsed));
        else if (name == L"PlacementMode") settings.placementMode = static_cast<unsigned>(std::max<long>(0, parsed));
        else if (name == L"MaterialProfile") { /* UI metadata; no controller command is derived from it. */ }
        else if (name == L"MirrorWidth") settings.mirrorWidth = parsed != 0;
        return S_OK;
    };
    XmlNodeType nodeType{};
    while ((hr = reader->Read(&nodeType)) == S_OK) {
        if (nodeType == XmlNodeType_Element) {
            const wchar_t* local = nullptr;
            UINT localLength = 0;
            hr = reader->GetLocalName(&local, &localLength);
            if (FAILED(hr) || !local) return FAILED(hr) ? hr : HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            const std::wstring elementName(local, localLength);
            if (elementName == L"Feature") {
                std::wstring featureName;
                if (GetAttribute(reader.Get(), L"name", featureName)) {
                    const auto separator = featureName.find_last_of(L':');
                    const std::wstring localFeature = separator == std::wstring::npos
                        ? featureName : featureName.substr(separator + 1);
                    inHOSACOFeature = localFeature == L"HC630Settings" ||
                        localFeature == L"JobHC630Settings" ||
                        localFeature == L"PageHC630Settings";
                } else {
                    inHOSACOFeature = false;
                }
                propertyName.clear();
            } else if (elementName == L"ParameterInit") {
                inParameterInit = true;
                parameterName.clear();
                std::wstring rawName;
                if (GetAttribute(reader.Get(), L"name", rawName)) {
                    const auto separator = rawName.find_last_of(L':');
                    const std::wstring localParameter = separator == std::wstring::npos
                        ? rawName : rawName.substr(separator + 1);
                    parameterName = localParameter;
                    if (localParameter == L"PageMediaSizeMediaSizeWidth") parameterName = L"StandardMediaWidth";
                    else if (localParameter == L"PageMediaSizeMediaSizeHeight") parameterName = L"StandardMediaLength";
                }
            } else if (inHOSACOFeature && elementName == L"ScoredProperty") {
                std::wstring rawName;
                propertyName.clear();
                if (GetAttribute(reader.Get(), L"name", rawName)) {
                    const auto separator = rawName.find_last_of(L':');
                    propertyName = separator == std::wstring::npos ? rawName : rawName.substr(separator + 1);
                }
            } else if (inHOSACOFeature && elementName == L"ParameterRef" && !propertyName.empty()) {
                std::wstring rawReference;
                if (GetAttribute(reader.Get(), L"name", rawReference)) {
                    const auto separator = rawReference.find_last_of(L':');
                    const std::wstring localReference = separator == std::wstring::npos
                        ? rawReference : rawReference.substr(separator + 1);
                    privateParameterReferences.emplace_back(propertyName, localReference);
                }
            }
        } else if (nodeType == XmlNodeType_Text && inParameterInit && !parameterName.empty()) {
            const wchar_t* raw = nullptr;
            UINT rawLength = 0;
            hr = reader->GetValue(&raw, &rawLength);
            if (FAILED(hr) || !raw) return FAILED(hr) ? hr : HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            const std::wstring value(raw, rawLength);
            parameterValues[parameterName] = value;
            if (parameterName == L"StandardMediaWidth" || parameterName == L"StandardMediaLength") {
                wchar_t* valueEnd = nullptr;
                const unsigned long long microns = _wcstoui64(value.c_str(), &valueEnd, 10);
                if (valueEnd == value.c_str() || !valueEnd || *valueEnd != L'\0' ||
                    microns < 30000 || microns > 4980000)
                    return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                const double mm = static_cast<double>(microns) / 1000.0;
                if (parameterName == L"StandardMediaWidth" && !privateWidthSpecified) {
                    settings.mediaWidthMm = mm;
                    specified = true;
                } else if (parameterName == L"StandardMediaLength" && !privateLengthSpecified) {
                    settings.mediaLengthMm = mm;
                    specified = true;
                }
            }
        } else if (nodeType == XmlNodeType_Text && inHOSACOFeature && !propertyName.empty()) {
            const wchar_t* raw = nullptr;
            UINT rawLength = 0;
            hr = reader->GetValue(&raw, &rawLength);
            if (FAILED(hr) || !raw) return FAILED(hr) ? hr : HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            const std::wstring value(raw, rawLength);
            hr = applyPrivateProperty(propertyName, value);
            if (FAILED(hr)) return hr;
            propertyName.clear();
            specified = true;
        } else if (nodeType == XmlNodeType_EndElement) {
            const wchar_t* local = nullptr;
            UINT localLength = 0;
            hr = reader->GetLocalName(&local, &localLength);
            if (FAILED(hr) || !local) return FAILED(hr) ? hr : HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
            const std::wstring elementName(local, localLength);
            if (elementName == L"ScoredProperty") propertyName.clear();
            else if (elementName == L"ParameterInit") {
                inParameterInit = false;
                parameterName.clear();
            } else if (elementName == L"Feature") {
                inHOSACOFeature = false;
                propertyName.clear();
            }
        }
    }
    if (FAILED(hr)) return hr;
    for (const auto& reference : privateParameterReferences) {
        const auto value = parameterValues.find(reference.second);
        if (value == parameterValues.end())
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        hr = applyPrivateProperty(reference.first, value->second);
        if (FAILED(hr)) return hr;
        specified = true;
    }
    return specified ? S_OK : S_FALSE;
}

HRESULT ReadPageJobSettings(IPartPrintTicket* ticket, bool& specified,
                            hosaco::xps::PageOptions& settings) {
    specified = false;
    if (!ticket) return S_FALSE;
    ComPtr<IPrintReadStream> input;
    const HRESULT hr = ticket->GetStream(input.GetAddressOf());
    if (FAILED(hr) || !input) return FAILED(hr) ? hr : E_NOINTERFACE;
    return ReadPageJobSettingsStream(input.Get(), specified, settings);
}

void ApplyPageJobSettings(IPartPrintTicket* ticket,
                          hosaco::xps::PageOptions& inherited) noexcept {
    try {
        // Document/sequence/page tickets are overlays on the inherited JobPrintTicket.
        // Parse into a snapshot first: ReadPageJobSettingsStream can discover an invalid
        // later parameter after it has already parsed earlier values. Never let a
        // malformed child ticket partially overwrite a valid job-level configuration.
        hosaco::xps::PageOptions candidate = inherited;
        bool specified = false;
        const HRESULT hr = ReadPageJobSettings(ticket, specified, candidate);
        if (FAILED(hr)) {
            Trace("Could not read the HOSACO per-job PrintTicket; retaining inherited settings.");
            return;
        }
        if (hr == S_OK && specified) {
            inherited = candidate;
            char summary[256]{};
            sprintf_s(summary, sizeof(summary),
                "Applied PrintTicket settings atomically: media=%.3fx%.3fmm margin=%.3fmm offset=%.3f,%.3fmm rotation=%u placement=%u mirror=%u",
                inherited.mediaWidthMm, inherited.mediaLengthMm, inherited.marginMm,
                inherited.offsetXmm, inherited.offsetYmm, inherited.rotationDegrees,
                inherited.placementMode, inherited.mirrorWidth ? 1u : 0u);
            Trace(summary);
        }
    } catch (...) {
        Trace("Unexpected error while reading HOSACO per-job PrintTicket; retaining inherited settings.");
    }
}


HRESULT RenderFixedPage(IFixedPage* fixedPage, const std::string& markup, std::string& pdl,
                        const hosaco::xps::PageOptions& requestedOptions) {
    if (!fixedPage) return E_POINTER;
    ComPtr<IStream> memory;
    HRESULT hr = MakeMemoryStream(markup, memory);
    if (FAILED(hr)) return hr;

    ComPtr<IXmlReader> reader;
    hr = CreateXmlReader(__uuidof(IXmlReader), reinterpret_cast<void**>(reader.GetAddressOf()), nullptr);
    if (FAILED(hr)) return hr;
    hr = reader->SetProperty(XmlReaderProperty_DtdProcessing, DtdProcessing_Prohibit);
    if (FAILED(hr)) return hr;
    hr = reader->SetInput(memory.Get());
    if (FAILED(hr)) return hr;

    double pageWidthDip = 0.0, pageHeightDip = 0.0;
    struct CanvasState {
        hosaco::xps::Matrix matrix{};
        std::vector<hosaco::xps::Rect> clips;
    };
    std::vector<CanvasState> canvasStack(1);
    std::vector<hosaco::xps::Figure> allFigures;
    size_t pagePointCount = 0;
    size_t parsedPathCount = 0;
    size_t parsedGlyphCount = 0;
    size_t parsedFigureCount = 0;
    size_t parsedFlattenedPointCount = 0;
    constexpr std::size_t kMaxPageEmbeddedFontBytes = 64u * 1024u * 1024u;
    std::size_t pageEmbeddedFontBytes = 0;
    struct PageFont {
        hosaco::xps::XpsEmbeddedFontResource resource;
        hosaco::xps::XpsDirectWriteFont directWriteFont;
    };
    std::map<std::wstring, std::unique_ptr<PageFont>> pageFonts;
    struct PendingPath {
        bool active{false};
        bool dataAttributeSeen{false};
        bool dataPropertySeen{false};
        bool insideDataProperty{false};
        bool insidePathGeometry{false};
        bool pathGeometrySeen{false};
        bool insideFiguresProperty{false};
        bool figuresPropertySeen{false};
        bool insidePathFigure{false};
        bool insideSegmentsProperty{false};
        bool pathFigureClosed{false};
        bool pathFigureHasSegment{false};
        bool hasClip{false};
        bool hasFillAttribute{false};
        bool hasStrokeAttribute{false};
        bool hasStrokeThicknessAttribute{false};
        bool strokeThicknessValid{false};
        double strokeThicknessDip{0.0};
        std::size_t filledFigureCount{0};
        std::size_t unfilledFigureCount{0};
        std::vector<bool> pathFigureFillFlags;
        std::string data;
        std::wstring clipData;
        hosaco::xps::Matrix matrix{};
        hosaco::xps::Matrix geometryMatrix{};
    };
    PendingPath pendingPath;
    auto finishPendingPath = [&]() -> HRESULT {
        if (!pendingPath.active || pendingPath.insideDataProperty ||
            pendingPath.insidePathGeometry || pendingPath.insideFiguresProperty ||
            pendingPath.insidePathFigure || pendingPath.insideSegmentsProperty ||
            pendingPath.data.empty()) {
            Trace("Unsupported Path.Data representation: expected explicit Data or one Path.Data/PathGeometry Figures attribute.");
            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
        }

        auto figures = hosaco::xps::parsePathData(pendingPath.data, 0.25);
        try {
            hosaco::xps::applyPathFillSemantics(
                figures, pendingPath.hasFillAttribute,
                pendingPath.hasStrokeAttribute, pendingPath.pathFigureFillFlags);
        } catch (const std::invalid_argument&) {
            Trace("XPS PathFigure IsFilled metadata does not match the parsed geometry figures.");
            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
        }
        const size_t sourceFigureCount = figures.size();
        size_t sourcePointCount = 0;
        size_t sourceClosedFigureCount = 0;
        size_t fillOnlyFigureCount = 0;
        for (const auto& figure : figures) {
            sourcePointCount += figure.points.size();
            if (figure.closed) ++sourceClosedFigureCount;
            if (figure.filledOnly) ++fillOnlyFigureCount;
        }
        const size_t sourceOpenFigureCount = sourceFigureCount - sourceClosedFigureCount;
        if (figures.size() > kMaxPageFigures - allFigures.size()) {
            Trace("XPS FixedPage exceeds the supported vector-figure limit.");
            return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
        }
        for (const auto& figure : figures) {
            if (figure.points.size() > kMaxPagePoints - pagePointCount) {
                Trace("XPS FixedPage exceeds the supported vector-point limit.");
                return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
            }
            pagePointCount += figure.points.size();
        }

        const auto figureMatrix = Multiply(pendingPath.matrix, pendingPath.geometryMatrix);
        figures = hosaco::xps::applyTransform(figures, figureMatrix);
        // Path.Clip is a sibling property of Path.Data: PathGeometry.Transform
        // transforms only the data geometry, not the clip geometry.
        if (pendingPath.hasClip &&
            !hosaco::xps::applyAxisAlignedRectClip(
                figures, Narrow(pendingPath.clipData.c_str()), pendingPath.matrix)) {
            Trace("Unsupported Path.Clip: only explicit axis-aligned rectangular clips (including axis-aligned transforms) are supported. Refusing to ignore the clip.");
            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
        }

        for (const auto& clip : canvasStack.back().clips) {
            figures = hosaco::xps::clipFigures(
                figures, clip.xmin, clip.ymin, clip.xmax, clip.ymax);
        }
        size_t retainedPointCount = 0;
        size_t visibleFigureCount = 0;
        for (const auto& figure : figures) {
            retainedPointCount += figure.points.size();
            if (figure.visible) ++visibleFigureCount;
        }
        ++parsedPathCount;
        parsedFigureCount += figures.size();
        parsedFlattenedPointCount += retainedPointCount;
        char thicknessText[48]{};
        if (!pendingPath.hasStrokeThicknessAttribute) {
            strcpy_s(thicknessText, "missing");
        } else if (pendingPath.strokeThicknessValid) {
            sprintf_s(thicknessText, sizeof(thicknessText), "%.4f", pendingPath.strokeThicknessDip);
        } else {
            strcpy_s(thicknessText, "resource-or-invalid");
        }
        char pathDiagnostic[512]{};
        sprintf_s(pathDiagnostic, sizeof(pathDiagnostic),
            "XPS Path #%zu parsed: source figures=%zu, source points=%zu, closed=%zu, open=%zu, IsFilledTrue=%zu, IsFilledFalse=%zu, VisibleFigures=%zu, FillOnlyFigures=%zu, FillAttr=%u, StrokeAttr=%u, StrokeThicknessDip=%s, retained figures=%zu, retained points=%zu, clipped=%u. Geometry values are not logged.",
            parsedPathCount, sourceFigureCount, sourcePointCount,
            sourceClosedFigureCount, sourceOpenFigureCount,
            pendingPath.filledFigureCount, pendingPath.unfilledFigureCount,
            visibleFigureCount, fillOnlyFigureCount,
            pendingPath.hasFillAttribute ? 1u : 0u,
            pendingPath.hasStrokeAttribute ? 1u : 0u,
            thicknessText, figures.size(), retainedPointCount,
            pendingPath.hasClip ? 1u : 0u);
        Trace(pathDiagnostic);
        allFigures.insert(allFigures.end(), figures.begin(), figures.end());
        pendingPath = PendingPath{};
        return S_OK;
    };
    XmlNodeType nodeType{};

    try {
        while ((hr = reader->Read(&nodeType)) == S_OK) {
            if (nodeType == XmlNodeType_Element) {
                const wchar_t* local = nullptr;
                UINT localLength = 0;
                if (FAILED(reader->GetLocalName(&local, &localLength))) return E_FAIL;
                const std::wstring name(local, localLength);
                const BOOL empty = reader->IsEmptyElement();

                if (name == L"FixedPage") {
                    std::wstring w, h;
                    if (!GetAttribute(reader.Get(), L"Width", w) || !GetAttribute(reader.Get(), L"Height", h))
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    pageWidthDip = ParsePositive(w);
                    pageHeightDip = ParsePositive(h);
                } else if (name == L"Canvas") {
                    if (HasUnsupportedVisualEffects(reader.Get(), false)) {
                        Trace("Unsupported Canvas effect: opacity other than 1 or OpacityMask. Refusing to plot potentially hidden geometry.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    auto next = canvasStack.back();
                    std::wstring transform;
                    if (GetAttribute(reader.Get(), L"RenderTransform", transform))
                        next.matrix = Multiply(next.matrix, hosaco::xps::Matrix::parse(Narrow(transform.c_str())));

                    std::wstring clipData;
                    if (GetAttribute(reader.Get(), L"Clip", clipData)) {
                        hosaco::xps::Rect localClip{}, pageClip{};
                        if (!hosaco::xps::parseAxisAlignedRectClip(Narrow(clipData.c_str()), localClip) ||
                            !hosaco::xps::transformAxisAlignedRect(localClip, next.matrix, pageClip)) {
                            Trace("Unsupported Canvas.Clip: only explicit axis-aligned rectangular clips (including axis-aligned transforms) are supported. Refusing to ignore the clip.");
                            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                        }
                        next.clips.push_back(pageClip);
                    }
                    if (!empty) canvasStack.push_back(std::move(next));
                } else if (IsUnsupportedPropertyElement(name)) {
                    Trace("Unsupported XPS property element: geometry data, clipping, opacity, and transforms must use supported explicit attributes.");
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                } else if (name == L"Glyphs") {
                    ++parsedGlyphCount;
                    Trace("XPS FixedPage contains a Glyphs visual element; entering glyph renderer.");
                    if (!empty) {
                        return GlyphDiagnosticFailure(1, "Glyphs diagnostic stage 0x6301: child content/property element.");
                    }
                    if (HasUnsupportedGlyphAttributes(reader.Get())) {
                        return GlyphDiagnosticFailure(2, "Glyphs diagnostic stage 0x6302: unsupported Glyphs attribute.");
                    }
                    if (HasUnsupportedVisualEffects(reader.Get(), false)) {
                        return GlyphDiagnosticFailure(3, "Glyphs diagnostic stage 0x6303: unsupported visual effect.");
                    }

                    std::wstring clipValue;
                    if (GetAttribute(reader.Get(), L"Clip", clipValue)) {
                        return GlyphDiagnosticFailure(4, "Glyphs diagnostic stage 0x6304: Glyphs Clip present.");
                    }

                    std::wstring deviceFontName;
                    if (GetAttribute(reader.Get(), L"DeviceFontName", deviceFontName) &&
                        !deviceFontName.empty()) {
                        return GlyphDiagnosticFailure(5, "Glyphs diagnostic stage 0x6305: DeviceFontName present.");
                    }

                    // Compare the legacy name lookup with an explicit unqualified-attribute
                    // enumeration. Use the enumerated, bounded NUL-terminated value for
                    // strict validation so a bad/partial reported length cannot silently
                    // truncate a valid XPS color.
                    std::wstring directFill;
                    const bool directFillFound =
                        GetAttribute(reader.Get(), L"Fill", directFill);
                    std::wstring fill;
                    UINT reportedFillLength = 0;
                    std::size_t terminatedFillLength = 0;
                    if (!GetUnqualifiedAttributeByEnumeration(
                            reader.Get(), L"Fill", fill,
                            &reportedFillLength, &terminatedFillLength)) {
                        return GlyphDiagnosticFailure(15, "Glyphs diagnostic stage 0x630F: XmlLite attribute enumeration could not read the unqualified Fill attribute.");
                    }
                    if (!directFillFound || directFill != fill ||
                        reportedFillLength != terminatedFillLength) {
                        char readDiagnostic[320]{};
                        int used = sprintf_s(
                            readDiagnostic, sizeof(readDiagnostic),
                            "Glyphs Fill reader differential: MoveToAttributeByName found=%u length=%zu; enumeration GetValue count=%u NUL length=%zu; UTF-16 units:",
                            directFillFound ? 1u : 0u,
                            directFill.size(),
                            reportedFillLength,
                            terminatedFillLength);
                        const std::size_t unitsToLog = (std::min)(fill.size(), std::size_t{12});
                        if (used > 0) {
                            for (std::size_t i = 0; i < unitsToLog; ++i) {
                                const int remaining = static_cast<int>(sizeof(readDiagnostic) - static_cast<std::size_t>(used));
                                if (remaining <= 1) break;
                                const int appended = sprintf_s(
                                    readDiagnostic + used, static_cast<std::size_t>(remaining),
                                    " %04X", static_cast<unsigned>(fill[i]));
                                if (appended <= 0) break;
                                used += appended;
                            }
                        }
                        Trace(readDiagnostic);
                    }

                    std::size_t invalidFillDigitIndex = 0;
                    const auto fillValidation = hosaco::xps::validateXpsGlyphFill(
                        fill, &invalidFillDigitIndex);
                    if (fillValidation != hosaco::xps::XpsGlyphFillValidation::Valid) {
                        char fillDiagnostic[192]{};
                        unsigned diagnosticStage = 17;
                        switch (fillValidation) {
                        case hosaco::xps::XpsGlyphFillValidation::WrongLength: {
                            // Encode three independent reader lengths into the
                            // PrintService Win32 error so CI can recover them from
                            // Event 824 without relying on OutputDebugString.
                            // Error code 0x6DRT: D=MoveToAttributeByName length
                            // (0xF means not found), R=IXmlReader::GetValue count,
                            // T=NUL-terminated length from explicit enumeration.
                            const unsigned directLengthNibble = directFillFound
                                ? static_cast<unsigned>((std::min)(directFill.size(), std::size_t{15}))
                                : 15u;
                            const unsigned reportedLengthNibble =
                                (std::min)(reportedFillLength, 15u);
                            const unsigned terminatedLengthNibble =
                                static_cast<unsigned>((std::min)(terminatedFillLength, std::size_t{15}));
                            const DWORD diagnosticCode =
                                0x6000u |
                                (directLengthNibble << 8) |
                                (reportedLengthNibble << 4) |
                                terminatedLengthNibble;
                            sprintf_s(
                                fillDiagnostic,
                                "Glyphs Fill diagnostic: expected 9 characters; actual=%zu; direct=%s/%u; GetValueCount=%u; NULLength=%zu; HRESULT low code encodes D/R/T nibbles.",
                                fill.size(),
                                directFillFound ? "found" : "missing",
                                directLengthNibble,
                                reportedFillLength,
                                terminatedFillLength);
                            Trace(fillDiagnostic);
                            return HRESULT_FROM_WIN32(diagnosticCode);
                        }
                        case hosaco::xps::XpsGlyphFillValidation::MissingHashPrefix:
                            diagnosticStage = 18;
                            sprintf_s(fillDiagnostic, "Glyphs Fill diagnostic: expected # prefix; first code unit=0x%04X.", static_cast<unsigned>(fill.empty() ? 0 : fill[0]));
                            break;
                        case hosaco::xps::XpsGlyphFillValidation::InvalidHexDigit:
                            diagnosticStage = static_cast<unsigned>(18 + invalidFillDigitIndex);
                            sprintf_s(fillDiagnostic, "Glyphs Fill diagnostic: invalid ASCII hex at string index %zu; code unit=0x%04X.", invalidFillDigitIndex, static_cast<unsigned>(fill[invalidFillDigitIndex]));
                            break;
                        case hosaco::xps::XpsGlyphFillValidation::FullyTransparent:
                            diagnosticStage = 28;
                            sprintf_s(fillDiagnostic, "Glyphs Fill diagnostic: alpha channel is zero.");
                            break;
                        default:
                            diagnosticStage = 29;
                            sprintf_s(fillDiagnostic, "Glyphs Fill diagnostic: unknown validator state.");
                            break;
                        }
                        return GlyphDiagnosticFailure(diagnosticStage, fillDiagnostic);
                    }

                    unsigned bidiLevelValue = 0;
                    std::wstring bidiLevelText;
                    if (GetAttribute(reader.Get(), L"BidiLevel", bidiLevelText)) {
                        double parsedBidiLevel = 0.0;
                        if (!ParseFiniteNumber(bidiLevelText, parsedBidiLevel) ||
                            parsedBidiLevel < 0.0 || parsedBidiLevel > 61.0 ||
                            std::floor(parsedBidiLevel) != parsedBidiLevel) {
                            return GlyphDiagnosticFailure(7, "Glyphs diagnostic stage 0x6307: invalid BidiLevel (expected integer 0..61).");
                        }
                        bidiLevelValue = static_cast<unsigned>(parsedBidiLevel);
                    }
                    const bool isRightToLeft = (bidiLevelValue & 1u) != 0;

                    std::wstring sideways;
                    bool isSideways = false;
                    if (GetAttribute(reader.Get(), L"IsSideways", sideways) &&
                        (!ParseXpsBoolean(sideways, isSideways) || isSideways)) {
                        return GlyphDiagnosticFailure(8, "Glyphs diagnostic stage 0x6308: IsSideways true or invalid.");
                    }

                    std::wstring simulations;
                    if (GetAttribute(reader.Get(), L"StyleSimulations", simulations) &&
                        _wcsicmp(simulations.c_str(), L"None") != 0) {
                        return GlyphDiagnosticFailure(9, "Glyphs diagnostic stage 0x6309: StyleSimulations present.");
                    }

                    std::wstring fontUri;
                    std::wstring unicodeString;
                    std::wstring indices;
                    std::wstring emSizeText;
                    std::wstring originXText;
                    std::wstring originYText;
                    if (!GetAttribute(reader.Get(), L"FontUri", fontUri) || fontUri.empty() ||
                        fontUri.find(L"{") != std::wstring::npos ||
                        !GetAttribute(reader.Get(), L"UnicodeString", unicodeString) ||
                        unicodeString.empty() ||
                        !GetAttribute(reader.Get(), L"FontRenderingEmSize", emSizeText) ||
                        !GetAttribute(reader.Get(), L"OriginX", originXText) ||
                        !GetAttribute(reader.Get(), L"OriginY", originYText)) {
                        Trace("Glyphs requires FontUri, UnicodeString, FontRenderingEmSize, OriginX and OriginY.");
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    }
                    (void)GetAttribute(reader.Get(), L"Indices", indices);

                    double emSize = 0.0;
                    double originX = 0.0;
                    double originY = 0.0;
                    if (!ParseFiniteNumber(emSizeText, emSize) || emSize <= 0.0 ||
                        emSize > 4096.0 ||
                        !ParseFiniteNumber(originXText, originX) ||
                        !ParseFiniteNumber(originYText, originY)) {
                        Trace("Glyphs size or origin contains an invalid/non-finite value.");
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    }

                    auto fontIt = pageFonts.find(fontUri);
                    if (fontIt == pageFonts.end()) {
                        auto cachedFont = std::make_unique<PageFont>();
                        HRESULT fontHr = hosaco::xps::readXpsEmbeddedFontResource(
                            fixedPage, fontUri, cachedFont->resource);
                        if (FAILED(fontHr)) {
                            return MapGlyphNotSupported(
                                fontHr, 10,
                                "Glyphs diagnostic stage 0x630A: Font Reader/GetPagePart returned ERROR_NOT_SUPPORTED.");
                        }
                        if (cachedFont->resource.bytes.size() >
                            kMaxPageEmbeddedFontBytes - pageEmbeddedFontBytes) {
                            Trace("FixedPage exceeds the total embedded-font memory budget.");
                            return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
                        }

                        fontHr = cachedFont->directWriteFont.create(
                            cachedFont->resource.bytes,
                            cachedFont->resource.collectionFaceIndex);
                        if (FAILED(fontHr)) {
                            return MapGlyphNotSupported(
                                fontHr, 11,
                                "Glyphs diagnostic stage 0x630B: DirectWrite font Analyze/CreateFontFace returned ERROR_NOT_SUPPORTED.");
                        }

                        pageEmbeddedFontBytes += cachedFont->resource.bytes.size();
                        // DirectWrite owns an immutable memory copy. Release the Reader's
                        // duplicate immediately; no de-obfuscated font bytes reach disk.
                        std::vector<std::uint8_t>().swap(cachedFont->resource.bytes);
                        fontIt = pageFonts.emplace(fontUri, std::move(cachedFont)).first;
                    }

                    hosaco::xps::XpsGlyphRun glyphRun;
                    hr = hosaco::xps::buildXpsGlyphRun(
                        fontIt->second->directWriteFont.get(),
                        unicodeString,
                        indices,
                        static_cast<FLOAT>(emSize),
                        glyphRun,
                        isRightToLeft);
                    if (FAILED(hr)) {
                        return MapGlyphNotSupported(
                            hr, 12,
                            "Glyphs diagnostic stage 0x630C: Indices/UnicodeString mapping returned ERROR_NOT_SUPPORTED.");
                    }

                    std::vector<hosaco::xps::Figure> glyphFigures;
                    hr = hosaco::xps::renderXpsGlyphRunOutline(
                        fontIt->second->directWriteFont.get(),
                        glyphRun,
                        static_cast<FLOAT>(emSize),
                        glyphFigures);
                    if (FAILED(hr)) {
                        return MapGlyphNotSupported(
                            hr, 13,
                            "Glyphs diagnostic stage 0x630D: GetGlyphRunOutline/GeometrySink returned ERROR_NOT_SUPPORTED.");
                    }

                    if (glyphFigures.size() > kMaxPageFigures - allFigures.size()) {
                        Trace("XPS FixedPage exceeds the supported vector-figure limit after Glyphs outline conversion.");
                        return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
                    }
                    std::size_t glyphPointCount = 0;
                    for (const auto& figure : glyphFigures) {
                        if (figure.points.size() > kMaxPagePoints - pagePointCount - glyphPointCount) {
                            Trace("XPS FixedPage exceeds the supported vector-point limit after Glyphs outline conversion.");
                            return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
                        }
                        glyphPointCount += figure.points.size();
                    }
                    pagePointCount += glyphPointCount;

                    hosaco::xps::Matrix glyphTransform = canvasStack.back().matrix;
                    std::wstring localTransform;
                    if (GetAttribute(reader.Get(), L"RenderTransform", localTransform)) {
                        if (localTransform.find(L"{") != std::wstring::npos) {
                            return GlyphDiagnosticFailure(
                                14, "Glyphs diagnostic stage 0x630E: RenderTransform resource reference.");
                        }
                        glyphTransform = Multiply(
                            glyphTransform,
                            hosaco::xps::Matrix::parse(Narrow(localTransform.c_str())));
                    }

                    hosaco::xps::Matrix originTransform{};
                    originTransform.dx = originX;
                    originTransform.dy = originY;
                    glyphFigures = hosaco::xps::applyTransform(
                        glyphFigures, Multiply(glyphTransform, originTransform));

                    for (const auto& figure : glyphFigures) {
                        for (const auto& point : figure.points) {
                            if (!std::isfinite(point.x) || !std::isfinite(point.y) ||
                                std::abs(point.x) > 1000000.0 ||
                                std::abs(point.y) > 1000000.0) {
                                Trace("Glyphs transform produced a non-finite or excessive coordinate.");
                                return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                            }
                        }
                    }

                    for (const auto& clip : canvasStack.back().clips) {
                        glyphFigures = hosaco::xps::clipFigures(
                            glyphFigures, clip.xmin, clip.ymin, clip.xmax, clip.ymax);
                    }

                    allFigures.insert(
                        allFigures.end(), glyphFigures.begin(), glyphFigures.end());
                } else if (name == L"Image" || name == L"ImageBrush" || name == L"VisualBrush") {
                    Trace("Unsupported XPS raster/visual brush. Remove unsupported image content.");
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                } else if (name == L"Path") {
                    if (pendingPath.active) {
                        Trace("Nested Path elements are not valid in the supported FixedPage subset.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    if (HasUnsupportedVisualEffects(reader.Get(), true)) {
                        Trace("Unsupported Path effect: opacity other than 1, OpacityMask, or StrokeDashArray. Refusing to emit an inaccurate cut path.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }

                    pendingPath = PendingPath{};
                    pendingPath.active = true;
                    pendingPath.matrix = canvasStack.back().matrix;

                    std::wstring fillAttribute, strokeAttribute, strokeThicknessAttribute;
                    pendingPath.hasFillAttribute = GetAttribute(reader.Get(), L"Fill", fillAttribute);
                    pendingPath.hasStrokeAttribute = GetAttribute(reader.Get(), L"Stroke", strokeAttribute);
                    pendingPath.hasStrokeThicknessAttribute =
                        GetAttribute(reader.Get(), L"StrokeThickness", strokeThicknessAttribute);
                    if (pendingPath.hasStrokeThicknessAttribute) {
                        pendingPath.strokeThicknessValid =
                            ParseFiniteNumber(strokeThicknessAttribute, pendingPath.strokeThicknessDip);
                    }

                    std::wstring data;
                    if (GetAttribute(reader.Get(), L"Data", data)) {
                        if (data.find(L"{") != std::wstring::npos) {
                            Trace("Path.Data uses a resource reference; this build requires explicit path data.");
                            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                        }
                        pendingPath.dataAttributeSeen = true;
                        pendingPath.data = Narrow(data.c_str());
                    }

                    std::wstring transform;
                    if (GetAttribute(reader.Get(), L"RenderTransform", transform))
                        pendingPath.matrix = Multiply(
                            pendingPath.matrix,
                            hosaco::xps::Matrix::parse(Narrow(transform.c_str())));

                    pendingPath.hasClip = GetAttribute(reader.Get(), L"Clip", pendingPath.clipData);
                    if (empty) {
                        hr = finishPendingPath();
                        if (FAILED(hr)) return hr;
                    }
                } else if (name == L"Path.Data") {
                    if (!pendingPath.active || pendingPath.dataAttributeSeen ||
                        pendingPath.dataPropertySeen) {
                        Trace("Unsupported Path.Data property placement or duplicate geometry source.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    pendingPath.dataPropertySeen = true;
                    pendingPath.insideDataProperty = !empty;
                } else if (name == L"PathGeometry") {
                    if (!pendingPath.active || !pendingPath.insideDataProperty ||
                        pendingPath.pathGeometrySeen) {
                        Trace("PathGeometry is supported only as the single direct child of Path.Data.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }

                    std::wstring figures;
                    if (GetAttribute(reader.Get(), L"Figures", figures)) {
                        if (figures.empty() || figures.find(L"{") != std::wstring::npos) {
                            Trace("PathGeometry Figures must be explicit non-empty path data.");
                            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                        }
                        pendingPath.data = Narrow(figures.c_str());
                        pendingPath.figuresPropertySeen = true;
                    }
                    pendingPath.pathGeometrySeen = true;

                    std::wstring geometryTransform;
                    if (GetAttribute(reader.Get(), L"Transform", geometryTransform)) {
                        if (geometryTransform.find(L"{") != std::wstring::npos) {
                            Trace("PathGeometry.Transform resource references are not supported.");
                            return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                        }
                        // Geometry.Transform is applied to Path.Data only, before
                        // the enclosing Path and Canvas transforms. Keep it separate
                        // because Path.Clip is a sibling property and does not inherit it.
                        pendingPath.geometryMatrix =
                            hosaco::xps::Matrix::parse(Narrow(geometryTransform.c_str()));
                    }
                    pendingPath.insidePathGeometry = !empty;
                } else if (name == L"PathGeometry.Figures") {
                    if (!pendingPath.active || !pendingPath.insidePathGeometry ||
                        pendingPath.figuresPropertySeen || pendingPath.insideFiguresProperty ||
                        !pendingPath.data.empty() || empty) {
                        Trace("PathGeometry.Figures must be one non-empty explicit child collection.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    pendingPath.insideFiguresProperty = true;
                    pendingPath.figuresPropertySeen = true;
                } else if (name == L"PathFigure") {
                    if (!pendingPath.active || !pendingPath.insideFiguresProperty ||
                        pendingPath.insidePathFigure || empty) {
                        Trace("PathFigure must be a non-empty child of PathGeometry.Figures.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    std::string startPoint;
                    if (!ReadRequiredAttribute(reader.Get(), L"StartPoint", startPoint)) {
                        Trace("PathFigure requires an explicit StartPoint.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    std::wstring closed, filled;
                    bool isClosed = false, isFilled = true;
                    if (GetAttribute(reader.Get(), L"IsClosed", closed) &&
                        !ParseXpsBoolean(closed, isClosed)) {
                        Trace("PathFigure.IsClosed is not a valid XPS Boolean.");
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    }
                    if (GetAttribute(reader.Get(), L"IsFilled", filled) &&
                        !ParseXpsBoolean(filled, isFilled)) {
                        Trace("PathFigure.IsFilled is not a valid XPS Boolean.");
                        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                    }
                    if (isFilled) ++pendingPath.filledFigureCount;
                    else ++pendingPath.unfilledFigureCount;
                    pendingPath.pathFigureFillFlags.push_back(isFilled);
                    if (startPoint.size() + pendingPath.data.size() + 3 > kMaxPageMarkup) {
                        Trace("PathFigure collection exceeds the supported geometry-data limit.");
                        return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
                    }
                    pendingPath.data += " M ";
                    pendingPath.data += startPoint;
                    pendingPath.insidePathFigure = true;
                    pendingPath.pathFigureClosed = isClosed;
                    pendingPath.pathFigureHasSegment = false;
                } else if (name == L"PathFigure.Segments") {
                    if (!pendingPath.insidePathFigure || pendingPath.insideSegmentsProperty || empty) {
                        Trace("PathFigure.Segments must be one non-empty property collection.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    pendingPath.insideSegmentsProperty = true;
                } else if (pendingPath.insideSegmentsProperty) {
                    if (!AppendPathFigureSegment(reader.Get(), name, pendingPath.data)) {
                        Trace("Unsupported or malformed XPS PathFigure segment; only explicit line, polyline, cubic, quadratic, and arc segments are accepted.");
                        return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                    }
                    pendingPath.pathFigureHasSegment = true;
                } else if (pendingPath.insidePathGeometry) {
                    Trace("Unsupported PathGeometry child element or property placement.");
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                } else if (pendingPath.insideDataProperty) {
                    Trace("Path.Data supports only one explicit PathGeometry child.");
                    return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED);
                }
            } else if (nodeType == XmlNodeType_EndElement) {
                const wchar_t* local = nullptr;
                UINT localLength = 0;
                if (SUCCEEDED(reader->GetLocalName(&local, &localLength))) {
                    const std::wstring endedName(local, localLength);
                    if (endedName == L"PathFigure.Segments" && pendingPath.insideSegmentsProperty) {
                        pendingPath.insideSegmentsProperty = false;
                    } else if (endedName == L"PathFigure" && pendingPath.insidePathFigure) {
                        if (!pendingPath.pathFigureHasSegment) {
                            Trace("PathFigure has no supported drawing segments.");
                            return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
                        }
                        if (pendingPath.pathFigureClosed) pendingPath.data += " Z";
                        pendingPath.insidePathFigure = false;
                        pendingPath.pathFigureClosed = false;
                        pendingPath.pathFigureHasSegment = false;
                    } else if (endedName == L"PathGeometry.Figures" && pendingPath.insideFiguresProperty) {
                        pendingPath.insideFiguresProperty = false;
                    } else if (endedName == L"PathGeometry" && pendingPath.insidePathGeometry) {
                        pendingPath.insidePathGeometry = false;
                    } else if (endedName == L"Path.Data" && pendingPath.insideDataProperty) {
                        pendingPath.insideDataProperty = false;
                    } else if (endedName == L"Path" && pendingPath.active) {
                        hr = finishPendingPath();
                        if (FAILED(hr)) return hr;
                    } else if (endedName == L"Canvas" && canvasStack.size() > 1) {
                        canvasStack.pop_back();
                    }
                }
            }
        }
        if (hr != S_FALSE) return FAILED(hr) ? hr : E_FAIL;
    } catch (const std::length_error& e) {
        Trace(e.what());
        return HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE);
    } catch (const std::exception& e) {
        Trace(e.what());
        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    }

    if (pageWidthDip <= 0.0 || pageHeightDip <= 0.0) return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    char pageDiagnostic[256]{};
    sprintf_s(pageDiagnostic, sizeof(pageDiagnostic),
        "XPS FixedPage geometry summary: Paths=%zu, Glyphs=%zu, Figures=%zu, flattenedPoints=%zu.",
        parsedPathCount, parsedGlyphCount, parsedFigureCount, parsedFlattenedPointCount);
    Trace(pageDiagnostic);
    try {
        hosaco::xps::PageOptions options = requestedOptions;
        options.unitsPerMm = 40.0; // 40 controller units per millimetre, hardware-confirmed.
        options.maxDeviceWidthMm = 630.0;
        options.maxPageLengthMm = 5000.0;
        pdl = hosaco::xps::buildPageJob(allFigures, pageWidthDip, pageHeightDip, options);
        char outputDiagnostic[160]{};
        sprintf_s(outputDiagnostic, sizeof(outputDiagnostic),
            "XPS FixedPage conversion succeeded: rendered figures=%zu, output PDL bytes=%zu.",
            allFigures.size(), pdl.size());
        Trace(outputDiagnostic);
        return S_OK;
    } catch (const std::out_of_range&) {
        return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
    } catch (const std::exception& e) {
        Trace(e.what());
        return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
    }
}

HRESULT WriteAll(IPrintWriteStream* writer, const std::string& bytes) {
    if (!writer) return E_POINTER;
    size_t offset = 0;
    while (offset < bytes.size()) {
        const ULONG chunk = static_cast<ULONG>(std::min<size_t>(bytes.size() - offset, 64u * 1024u));
        ULONG written = 0;
        HRESULT hr = writer->WriteBytes(reinterpret_cast<const BYTE*>(bytes.data() + offset), chunk, &written);
        if (FAILED(hr)) return hr;
        if (written > chunk) return E_UNEXPECTED;
        if (!written) return STG_E_WRITEFAULT;
        offset += written;
    }
    return S_OK;
}

class HosacoFilter final : public IPrintPipelineFilter {
public:
    HosacoFilter() { ++g_objects; }
    ~HosacoFilter() { --g_objects; }

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        *ppv = nullptr;
        if (riid == __uuidof(IUnknown) || riid == __uuidof(IPrintPipelineFilter))
            *ppv = static_cast<IPrintPipelineFilter*>(this);
        if (!*ppv) return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&refs_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG left = static_cast<ULONG>(InterlockedDecrement(&refs_));
        if (!left) delete this;
        return left;
    }

    HRESULT STDMETHODCALLTYPE InitializeFilter(IInterFilterCommunicator* ifc,
        IPrintPipelinePropertyBag* propertyBag, IPrintPipelineManagerControl* control) override {
        if (!ifc || !propertyBag || !control) return E_POINTER;
        pipeline_ = control;

        // Windows 8.1+ exposes the merged user-default + job-level PrintTicket
        // through the pipeline property bag. Do not call GetStream here:
        // the stream factory may block until the pipeline starts.
        VARIANT jobTicket;
        VariantInit(&jobTicket);
        const HRESULT propertyHr = propertyBag->GetProperty(L"JobPrintTicket", &jobTicket);
        if (SUCCEEDED(propertyHr) && jobTicket.vt == VT_UNKNOWN && jobTicket.punkVal) {
            const HRESULT queryHr = jobTicket.punkVal->QueryInterface(
                __uuidof(IPrintReadStreamFactory),
                reinterpret_cast<void**>(jobPrintTicketFactory_.GetAddressOf()));
            if (SUCCEEDED(queryHr) && jobPrintTicketFactory_) {
                Trace("JobPrintTicket stream factory retained from pipeline property bag.");
            } else {
                Trace("JobPrintTicket property was present but did not expose IPrintReadStreamFactory.");
            }
        } else {
            char diagnostic[160]{};
            sprintf_s(diagnostic, sizeof(diagnostic),
                "JobPrintTicket property unavailable in pipeline property bag (HRESULT 0x%08X, VARTYPE %u).",
                static_cast<unsigned>(propertyHr), static_cast<unsigned>(jobTicket.vt));
            Trace(diagnostic);
        }
        VariantClear(&jobTicket);
        void* in = nullptr;
        HRESULT hr = ifc->RequestReader(&in);
        if (FAILED(hr)) return FilterStageFailure(hr, 1, "InitializeFilter.RequestReader");
        if (!in) return E_NOINTERFACE;
        provider_.Attach(static_cast<IXpsDocumentProvider*>(in));
        void* out = nullptr;
        hr = ifc->RequestWriter(&out);
        if (FAILED(hr)) return FilterStageFailure(hr, 2, "InitializeFilter.RequestWriter");
        if (!out) return E_NOINTERFACE;
        writer_.Attach(static_cast<IPrintWriteStream*>(out));
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE StartOperation() override {
        Trace("StartOperation entered: XPS filter received a print-pipeline job.");
        HRESULT hr = (provider_ && writer_) ? S_OK : E_POINTER;
        std::string wholeJob;
        ULONG pages = 0;
        hosaco::xps::PageOptions defaultJobSettings;
        defaultJobSettings.mediaWidthMm = 630.0;
        defaultJobSettings.mediaLengthMm = 1000.0;
        defaultJobSettings.marginMm = 0.0; // page coordinates are relative to the operator-set current head.
        defaultJobSettings.mirrorWidth = ReadConfiguredDefaultMirror();
        hosaco::xps::PageOptions jobLevelSettings = defaultJobSettings;
        hosaco::xps::PageOptions sequenceSettings = jobLevelSettings;

        // The job-level ticket is not guaranteed to be attached to the XPS
        // FixedDocumentSequence/FixedDocument/FixedPage parts. Read the merged
        // pipeline ticket here (not in InitializeFilter, which can deadlock).
        if (jobPrintTicketFactory_) {
            ComPtr<IPrintReadStream> jobTicketStream;
            const HRESULT streamHr = jobPrintTicketFactory_->GetStream(
                jobTicketStream.GetAddressOf());
            if (SUCCEEDED(streamHr) && jobTicketStream) {
                bool jobTicketSpecified = false;
                hosaco::xps::PageOptions parsedJobSettings = jobLevelSettings;
                const HRESULT parseHr = ReadPageJobSettingsStream(
                    jobTicketStream.Get(), jobTicketSpecified, parsedJobSettings);
                if (SUCCEEDED(parseHr) && jobTicketSpecified) {
                    jobLevelSettings = parsedJobSettings;
                    sequenceSettings = jobLevelSettings;
                    char summary[256]{};
                    sprintf_s(summary, sizeof(summary),
                        "Applied merged JobPrintTicket settings: media=%.3fx%.3fmm margin=%.3fmm offset=%.3f,%.3fmm rotation=%u placement=%u mirror=%u",
                        jobLevelSettings.mediaWidthMm, jobLevelSettings.mediaLengthMm,
                        jobLevelSettings.marginMm, jobLevelSettings.offsetXmm,
                        jobLevelSettings.offsetYmm, jobLevelSettings.rotationDegrees,
                        jobLevelSettings.placementMode, jobLevelSettings.mirrorWidth ? 1u : 0u);
                    Trace(summary);
                } else {
                    char diagnostic[192]{};
                    sprintf_s(diagnostic, sizeof(diagnostic),
                        "JobPrintTicket stream parsed without settings or failed (HRESULT 0x%08X).",
                        static_cast<unsigned>(parseHr));
                    Trace(diagnostic);
                }
            } else {
                char diagnostic[160]{};
                sprintf_s(diagnostic, sizeof(diagnostic),
                    "JobPrintTicket GetStream failed (HRESULT 0x%08X).",
                    static_cast<unsigned>(streamHr));
                Trace(diagnostic);
            }
        }

        hosaco::xps::PageOptions documentSettings = sequenceSettings;
        while (!shutdown_.load()) {
            ComPtr<IUnknown> part;
            hr = provider_->GetXpsPart(part.GetAddressOf());
            if (FAILED(hr)) {
                hr = FilterStageFailure(hr, 3, "StartOperation.GetXpsPart");
                break;
            }
            if (!part) {
                Trace("GetXpsPart returned no further document parts.");
                break;
            }

            ComPtr<IFixedDocumentSequence> fixedSequence;
            if (SUCCEEDED(part.As(&fixedSequence))) {
                Trace("XPS part: FixedDocumentSequence.");
                // A new sequence inherits the merged job-level ticket; resetting
                // to defaults here would silently discard the user's custom media.
                sequenceSettings = jobLevelSettings;
                ComPtr<IPartPrintTicket> ticket;
                if (SUCCEEDED(fixedSequence->GetPrintTicket(ticket.GetAddressOf())) && ticket)
                    ApplyPageJobSettings(ticket.Get(), sequenceSettings);
                documentSettings = sequenceSettings;
                continue;
            }

            ComPtr<IFixedDocument> fixedDocument;
            if (SUCCEEDED(part.As(&fixedDocument))) {
                Trace("XPS part: FixedDocument.");
                documentSettings = sequenceSettings;
                ComPtr<IPartPrintTicket> ticket;
                if (SUCCEEDED(fixedDocument->GetPrintTicket(ticket.GetAddressOf())) && ticket)
                    ApplyPageJobSettings(ticket.Get(), documentSettings);
                continue;
            }

            ComPtr<IFixedPage> fixedPage;
            if (SUCCEEDED(part.As(&fixedPage))) {
                Trace("XPS part: FixedPage; beginning page stream read and render.");
                hosaco::xps::PageOptions pageSettings = documentSettings;
                ComPtr<IPartPrintTicket> ticket;
                if (SUCCEEDED(fixedPage->GetPrintTicket(ticket.GetAddressOf())) && ticket)
                    ApplyPageJobSettings(ticket.Get(), pageSettings);

                ComPtr<IPrintReadStream> input;
                hr = fixedPage->GetStream(input.GetAddressOf());
                if (FAILED(hr)) {
                    hr = FilterStageFailure(hr, 4, "FixedPage.GetStream");
                    break;
                }
                std::string markup;
                hr = ReadMarkup(input.Get(), markup);
                if (FAILED(hr)) {
                    hr = FilterStageFailure(hr, 5, "FixedPage.ReadMarkup");
                    break;
                }
                std::string pdl;
                hr = RenderFixedPage(fixedPage.Get(), markup, pdl, pageSettings);
                if (FAILED(hr)) {
                    hr = FilterStageFailure(hr, 6, "FixedPage.RenderFixedPage");
                    break;
                }
                if (wholeJob.size() + pdl.size() > kMaxJobBytes) {
                    hr = FilterStageFailure(HRESULT_FROM_WIN32(ERROR_FILE_TOO_LARGE), 7, "StartOperation.JobSizeLimit");
                    break;
                }
                wholeJob += pdl;
                ++pages;
                char pageDiagnostic[192]{};
                sprintf_s(pageDiagnostic, sizeof(pageDiagnostic),
                    "FixedPage rendered successfully: page=%lu, PDL bytes=%zu.",
                    static_cast<unsigned long>(pages), pdl.size());
                Trace(pageDiagnostic);
            }
        }

        if (SUCCEEDED(hr) && !shutdown_.load()) {
            if (!pages) {
                hr = FilterStageFailure(HRESULT_FROM_WIN32(ERROR_NOT_FOUND), 11, "StartOperation.NoRenderedPages");
            } else if (pages != 1) {
                Trace("Multi-page XPS jobs are not enabled until page advance and per-page origin are hardware-verified.");
                hr = FilterStageFailure(HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED), 12, "StartOperation.MultiPageNotSupported");
            } else if (wholeJob.empty()) {
                // A blank FixedPage is a valid no-op. Do not send an empty job,
                // home, or page-advance command to the physical plotter.
                Trace("Blank FixedPage completed as a no-op; no plotter commands were emitted.");
            } else {
                char jobDiagnostic[160]{};
                sprintf_s(jobDiagnostic, sizeof(jobDiagnostic),
                    "Writing completed XPS job to downstream print stream: pages=%lu, PDL bytes=%zu.",
                    static_cast<unsigned long>(pages), wholeJob.size());
                Trace(jobDiagnostic);
                hr = WriteAll(writer_.Get(), wholeJob);
                if (SUCCEEDED(hr)) Trace("Downstream print stream accepted the complete PDL payload.");
                if (FAILED(hr))
                    hr = FilterStageFailure(hr, 8, "StartOperation.WriteAll");
            }
        }
        if (writer_) {
            ComPtr<IPrintWriteStreamFlush> flush;
            if (SUCCEEDED(hr)) {
                const HRESULT queryFlush = writer_.As(&flush);
                // Keep the original optional-interface behavior: failure to query
                // IPrintWriteStreamFlush is not itself a print failure.
                if (SUCCEEDED(queryFlush) && flush) {
                    hr = flush->FlushData();
                    if (FAILED(hr))
                        hr = FilterStageFailure(hr, 10, "StartOperation.FlushData");
                } else if (FAILED(queryFlush)) {
                    char diagnostic[192]{};
                    sprintf_s(diagnostic, sizeof(diagnostic),
                        "Optional IPrintWriteStreamFlush interface unavailable: HRESULT 0x%08X.",
                        static_cast<unsigned>(queryFlush));
                    Trace(diagnostic);
                }
            }
            // IPrintWriteStream::Close returns void; FlushData is the
            // HRESULT-bearing completion check for this pipeline stream.
            writer_->Close();
        }
        if (FAILED(hr)) {
            char diagnostic[160]{};
            sprintf_s(diagnostic, sizeof(diagnostic),
                "StartOperation completed with HRESULT 0x%08X; shutting down the XPS print pipeline.",
                static_cast<unsigned>(hr));
            Trace(diagnostic);
            if (pipeline_) pipeline_->RequestShutdown(hr, nullptr);
        }
        if (pipeline_) pipeline_->FilterFinished();
        return hr;
    }

    HRESULT STDMETHODCALLTYPE ShutdownOperation() override {
        shutdown_.store(true);
        return S_OK;
    }

private:
    volatile LONG refs_{1};
    std::atomic_bool shutdown_{false};
    ComPtr<IXpsDocumentProvider> provider_;
    ComPtr<IPrintWriteStream> writer_;
    ComPtr<IPrintPipelineManagerControl> pipeline_;
    ComPtr<IPrintReadStreamFactory> jobPrintTicketFactory_;
};

class HosacoClassFactory final : public IClassFactory {
public:
    HosacoClassFactory() { ++g_objects; }
    ~HosacoClassFactory() { --g_objects; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        *ppv = nullptr;
        if (riid == __uuidof(IUnknown) || riid == __uuidof(IClassFactory)) *ppv = static_cast<IClassFactory*>(this);
        if (!*ppv) return E_NOINTERFACE;
        AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&refs_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG left = static_cast<ULONG>(InterlockedDecrement(&refs_));
        if (!left) delete this;
        return left;
    }
    HRESULT STDMETHODCALLTYPE CreateInstance(IUnknown* outer, REFIID riid, void** ppv) override {
        if (outer) return CLASS_E_NOAGGREGATION;
        HosacoFilter* filter = new (std::nothrow) HosacoFilter();
        if (!filter) return E_OUTOFMEMORY;
        const HRESULT hr = filter->QueryInterface(riid, ppv);
        filter->Release();
        return hr;
    }
    HRESULT STDMETHODCALLTYPE LockServer(BOOL lock) override {
        if (lock) ++g_locks; else --g_locks;
        return S_OK;
    }
private:
    volatile LONG refs_{1};
};
} // namespace

extern "C" HRESULT STDAPICALLTYPE HosacoDllGetClassObject(REFCLSID clsid, REFIID iid, void** ppv) {
    if (clsid != CLSID_HOSACO_HC630_Filter) return CLASS_E_CLASSNOTAVAILABLE;
    HosacoClassFactory* factory = new (std::nothrow) HosacoClassFactory();
    if (!factory) return E_OUTOFMEMORY;
    const HRESULT hr = factory->QueryInterface(iid, ppv);
    factory->Release();
    return hr;
}

extern "C" HRESULT STDAPICALLTYPE HosacoDllCanUnloadNow() {
    return (g_objects.load() == 0 && g_locks.load() == 0) ? S_OK : S_FALSE;
}

// Do not provide a custom DllMain. The statically linked CRT's
// _DllMainCRTStartup must receive DLL_THREAD_ATTACH/DETACH notifications.
