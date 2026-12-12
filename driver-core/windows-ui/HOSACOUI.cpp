#define NOMINMAX
#define INITGUID
#include <windows.h>
#include <objbase.h>
#include <commctrl.h>
#include <commdlg.h>
#include <winspool.h>
#include <compstui.h>
#include <prsht.h>
#include <winddiui.h>
#include <msxml6.h>
#include <printoem.h>
#include <prdrvcom.h>
#include <prcomoem.h>
#include <oleauto.h>
#include <strsafe.h>
#include <shellapi.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <cwctype>
#include <new>
#include <string>
#include <vector>
#include "resource.h"
#include "PdlPreviewCanvas.hpp"

#pragma comment(lib, "comctl32.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "oleaut32.lib")
#pragma comment(lib, "uuid.lib")
#pragma comment(lib, "winspool.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "msxml6.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "advapi32.lib")

namespace {
constexpr DWORD kSignature = 0x41434F48; // HOCA
constexpr DWORD kVersion = 1;
constexpr int kDefaultWidthMm = 630;
constexpr int kDefaultLengthMm = 1000;
constexpr int kMinWidthMm = 30;
constexpr int kMaxWidthMm = 630;
constexpr int kMinLengthMm = 30;
constexpr int kMaxLengthMm = 4980;
constexpr int kMaxMarginMm = 100;
constexpr int kMaxOffsetMm = 1000;
constexpr wchar_t kPrivateNamespace[] = L"https://ashkghalam.ir/printschema/hc630/1";
#if defined(HOSACO_DIAG_PT_PAGE_SCOPE)
constexpr wchar_t kPrivateFeatureLocalName[] = L"PageHC630Settings";
constexpr wchar_t kPrivateParameterPrefix[] = L"PageHC630";
#else
// Print Schema reserves root Feature and Parameter names to the standard Job/Document/Page scopes.
constexpr wchar_t kPrivateFeatureLocalName[] = L"JobHC630Settings";
constexpr wchar_t kPrivateParameterPrefix[] = L"JobHC630";
#endif
constexpr wchar_t kPsfNamespace[] = L"http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework";
constexpr wchar_t kPskNamespace[] = L"http://schemas.microsoft.com/windows/2003/08/printing/printschemakeywords";

HINSTANCE g_instance = nullptr;
volatile LONG g_objectCount = 0;
volatile LONG g_serverLocks = 0;
#if defined(HOSACO_DIAGNOSTIC_VERIFY_STAGE)
volatile LONG g_verifyFailureStage = 0;
volatile LONG g_verifyFailureHresult = S_OK;
#endif

// Temporary diagnostic trace for proving whether Unidrv actually loads and calls
// this OEM UI plug-in. The log is written only when a UI interface method runs;
// DllMain deliberately performs no file I/O under the loader lock.
void TraceOemUi(const wchar_t* eventText) noexcept {
    wchar_t programData[MAX_PATH]{};
    const DWORD length = GetEnvironmentVariableW(L"ProgramData", programData, MAX_PATH);
    if (!length || length >= MAX_PATH) return;

    CreateDirectoryW(L"C:\\ProgramData\\HOSACO", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630\\Logs", nullptr);

    wchar_t path[MAX_PATH]{};
    if (FAILED(StringCchPrintfW(path, ARRAYSIZE(path),
        L"%s\\HOSACO\\HC-630\\Logs\\OEMUI-runtime.log", programData))) return;

    HANDLE file = CreateFileW(path, FILE_APPEND_DATA,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) return;

    wchar_t line[1200]{};
    const int count = _snwprintf_s(line, ARRAYSIZE(line), _TRUNCATE,
        L"PID=%lu TICK=%llu %s\r\n",
        GetCurrentProcessId(), GetTickCount64(), eventText ? eventText : L"(null)");
    if (count > 0) {
        DWORD written = 0;
        WriteFile(file, line, static_cast<DWORD>(count * sizeof(wchar_t)), &written, nullptr);
    }
    CloseHandle(file);
}

void TraceOemResult(const wchar_t* callbackName, HRESULT result) noexcept {
    wchar_t trace[320]{};
    if (SUCCEEDED(StringCchPrintfW(trace, ARRAYSIZE(trace),
        L"%s returned HRESULT 0x%08lX",
        callbackName ? callbackName : L"OEM callback",
        static_cast<unsigned long>(result)))) {
        TraceOemUi(trace);
    }
}

volatile LONG g_printTicketSnapshotCount = 0;

// Capture the exact PrintTicket at each mutation boundary. Separate files keep
// every snapshot independently parseable by XML tools.
void TracePrintTicketXml(IXMLDOMDocument2* ticket, const wchar_t* stage) noexcept {
    if (!ticket) return;
    const LONG sequence = InterlockedIncrement(&g_printTicketSnapshotCount);
    if (sequence > 64) return;

    BSTR xml = nullptr;
    const HRESULT xmlHr = ticket->get_xml(&xml);
    if (FAILED(xmlHr) || !xml) {
        if (xml) SysFreeString(xml);
        TraceOemUi(L"PrintTicket XML snapshot failed: IXMLDOMDocument2::get_xml.");
        return;
    }

    wchar_t programData[MAX_PATH]{};
    const DWORD length = GetEnvironmentVariableW(L"ProgramData", programData, MAX_PATH);
    if (!length || length >= MAX_PATH) {
        SysFreeString(xml);
        return;
    }

    CreateDirectoryW(L"C:\\ProgramData\\HOSACO", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630\\Logs", nullptr);

    wchar_t path[MAX_PATH]{};
    if (FAILED(StringCchPrintfW(path, ARRAYSIZE(path),
        L"%s\\HOSACO\\HC-630\\Logs\\PrintTicket-%lu-%llu-%02ld.xml",
        programData, GetCurrentProcessId(), GetTickCount64(), sequence))) {
        SysFreeString(xml);
        return;
    }

    HANDLE file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_DELETE,
        nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file != INVALID_HANDLE_VALUE) {
        const UINT xmlLength = SysStringLen(xml);
        DWORD written = 0;
        const DWORD byteCount = static_cast<DWORD>(xmlLength * sizeof(wchar_t));
        if (byteCount) WriteFile(file, xml, byteCount, &written, nullptr);
        CloseHandle(file);
        wchar_t trace[512]{};
        if (SUCCEEDED(StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"PrintTicket XML snapshot saved: %s (stage=%s, bytes=%lu)",
            path, stage ? stage : L"unspecified", byteCount))) {
            TraceOemUi(trace);
        }
    } else {
        TraceOemUi(L"PrintTicket XML snapshot file could not be created.");
    }
    SysFreeString(xml);
}

volatile LONG g_printCapabilitiesSnapshotCount = 0;

// Capture the exact PrintCapabilities document after the OEM provider has
// added its private Feature and ParameterDef definitions. This lets the CI
// artifact be checked independently of callback HRESULT values.
void TracePrintCapabilitiesXml(IXMLDOMDocument2* capabilities, const wchar_t* stage) noexcept {
    if (!capabilities) return;
    const LONG sequence = InterlockedIncrement(&g_printCapabilitiesSnapshotCount);
    if (sequence > 16) return;

    BSTR xml = nullptr;
    const HRESULT xmlHr = capabilities->get_xml(&xml);
    if (FAILED(xmlHr) || !xml) {
        if (xml) SysFreeString(xml);
        TraceOemUi(L"PrintCapabilities XML snapshot failed: IXMLDOMDocument2::get_xml.");
        return;
    }

    wchar_t programData[MAX_PATH]{};
    const DWORD length = GetEnvironmentVariableW(L"ProgramData", programData, MAX_PATH);
    if (!length || length >= MAX_PATH) {
        SysFreeString(xml);
        return;
    }

    CreateDirectoryW(L"C:\\ProgramData\\HOSACO", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630", nullptr);
    CreateDirectoryW(L"C:\\ProgramData\\HOSACO\\HC-630\\Logs", nullptr);

    wchar_t path[MAX_PATH]{};
    if (FAILED(StringCchPrintfW(path, ARRAYSIZE(path),
        L"%s\\HOSACO\\HC-630\\Logs\\PrintCapabilities-%lu-%llu-%02ld.xml",
        programData, GetCurrentProcessId(), GetTickCount64(), sequence))) {
        SysFreeString(xml);
        return;
    }

    HANDLE file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_DELETE,
        nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file != INVALID_HANDLE_VALUE) {
        const UINT xmlLength = SysStringLen(xml);
        DWORD written = 0;
        const DWORD byteCount = static_cast<DWORD>(xmlLength * sizeof(wchar_t));
        if (byteCount) WriteFile(file, xml, byteCount, &written, nullptr);
        CloseHandle(file);
        wchar_t trace[512]{};
        if (SUCCEEDED(StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"PrintCapabilities XML snapshot saved: %s (stage=%s, bytes=%lu)",
            path, stage ? stage : L"unspecified", byteCount))) {
            TraceOemUi(trace);
        }
    } else {
        TraceOemUi(L"PrintCapabilities XML snapshot file could not be created.");
    }
    SysFreeString(xml);
}

HBRUSH g_whiteBrush = nullptr;
HBRUSH g_navyBrush = nullptr;
HBRUSH g_editBrush = nullptr;

struct HOSACO_PRIVATE_DEVMODE {
    OEM_DMEXTRAHEADER header;
    DWORD mediaWidthMm;
    DWORD mediaLengthMm;
    DWORD marginMm;
    LONG offsetXmm;
    LONG offsetYmm;
    DWORD rotationDegrees; // 0 or 90
    DWORD placementMode;   // 0=start edge, 1=center, 2=fit to sheet
    DWORD materialProfile; // 0=general, 1=vinyl, 2=paper, 3=heat transfer, 4=other
    DWORD mirrorWidth;
};

enum class HOSACO_PAGE_KIND { Paper, Layout, Advanced };

struct PAGE_CONTEXT {
    HOSACO_PRIVATE_DEVMODE* settings;
    PDEVMODE publicSettings;
    bool persian;
    HOSACO_PAGE_KIND kind;
    DWORD pendingWidthMm = kDefaultWidthMm;
    DWORD pendingLengthMm = kDefaultLengthMm;
    WORD pendingOrientation = DMORIENT_PORTRAIT;
    std::wstring printerName;
    bool devicePage = false;
    DWORD queueStatusFlags = 0;
    bool queueMetadataRead = false;
    bool initializing = true;
    HANDLE printerHandle = nullptr;
};

struct MEDIA_PRESET {
    std::wstring name;
    DWORD widthMm = 0;
    DWORD lengthMm = 0;
};

struct CUSTOM_SIZE_CONTEXT {
    PAGE_CONTEXT* page;
    bool inches = false;
    std::vector<MEDIA_PRESET> presets;
};

constexpr wchar_t kMediaPresetsRegistryPath[] = L"Software\\HOSACO\\HC-630\\MediaPresets";
constexpr wchar_t kMediaPresetsTestRegistryPath[] = L"Software\\HOSACO\\HC-630\\__CI_TestMediaPresets";
constexpr DWORD kMaximumMediaPresets = 32;

bool IsValidMediaPresetDimensions(DWORD widthMm, DWORD lengthMm) {
    return widthMm >= kMinWidthMm && widthMm <= kMaxWidthMm &&
           lengthMm >= kMinLengthMm && lengthMm <= kMaxLengthMm;
}

bool IsValidMediaPresetName(const std::wstring& name) {
    if (name.empty() || name.size() > 48) return false;
    for (wchar_t ch : name) {
        if (ch < 32 || ch == L'\\' || ch == L'/' || ch == L':' || ch == L'*' ||
            ch == L'?' || ch == L'"' || ch == L'<' || ch == L'>' || ch == L'|')
            return false;
    }
    return true;
}

bool LoadMediaPresetsFromRegistry(std::vector<MEDIA_PRESET>& presets,
                                  const wchar_t* registryPath = kMediaPresetsRegistryPath) {
    presets.clear();
    HKEY key = nullptr;
    LONG status = RegOpenKeyExW(HKEY_CURRENT_USER, registryPath, 0, KEY_QUERY_VALUE, &key);
    if (status == ERROR_FILE_NOT_FOUND) return true;
    if (status != ERROR_SUCCESS) return false;

    for (DWORD index = 0; index < kMaximumMediaPresets + 64; ++index) {
        wchar_t name[256]{};
        DWORD nameLength = static_cast<DWORD>(_countof(name));
        DWORD type = 0;
        BYTE data[sizeof(DWORD) * 2]{};
        DWORD dataLength = sizeof(data);
        status = RegEnumValueW(key, index, name, &nameLength, nullptr, &type, data, &dataLength);
        if (status == ERROR_NO_MORE_ITEMS) break;
        if (status != ERROR_SUCCESS) continue;
        if (type != REG_BINARY || dataLength != sizeof(data) || nameLength == 0) continue;

        DWORD dimensions[2]{};
        std::memcpy(dimensions, data, sizeof(dimensions));
        if (IsValidMediaPresetName(name) &&
            IsValidMediaPresetDimensions(dimensions[0], dimensions[1])) {
            presets.push_back({name, dimensions[0], dimensions[1]});
        }
    }
    RegCloseKey(key);
    std::sort(presets.begin(), presets.end(), [](const MEDIA_PRESET& left, const MEDIA_PRESET& right) {
        return _wcsicmp(left.name.c_str(), right.name.c_str()) < 0;
    });
    return true;
}

bool SaveMediaPresetToRegistry(const std::wstring& name, DWORD widthMm, DWORD lengthMm,
                               const wchar_t* registryPath = kMediaPresetsRegistryPath) {
    if (!IsValidMediaPresetName(name) || !IsValidMediaPresetDimensions(widthMm, lengthMm))
        return false;
    HKEY key = nullptr;
    DWORD disposition = 0;
    LONG status = RegCreateKeyExW(HKEY_CURRENT_USER, registryPath, 0, nullptr, 0,
        KEY_QUERY_VALUE | KEY_SET_VALUE, nullptr, &key, &disposition);
    if (status != ERROR_SUCCESS) return false;
    if (disposition != REG_CREATED_NEW_KEY && disposition != REG_OPENED_EXISTING_KEY) {
        RegCloseKey(key);
        return false;
    }

    DWORD valueCount = 0;
    RegQueryInfoKeyW(key, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr,
                     &valueCount, nullptr, nullptr, nullptr, nullptr);
    DWORD existingType = 0;
    DWORD existingSize = 0;
    const LONG existingStatus = RegQueryValueExW(key, name.c_str(), nullptr,
        &existingType, nullptr, &existingSize);
    const bool alreadyExists = existingStatus == ERROR_SUCCESS;
    if (existingStatus != ERROR_SUCCESS && existingStatus != ERROR_FILE_NOT_FOUND) {
        RegCloseKey(key);
        return false;
    }
    if (!alreadyExists && valueCount >= kMaximumMediaPresets) {
        RegCloseKey(key);
        return false;
    }

    const DWORD dimensions[2] = {widthMm, lengthMm};
    status = RegSetValueExW(key, name.c_str(), 0, REG_BINARY,
        reinterpret_cast<const BYTE*>(dimensions), sizeof(dimensions));
    RegCloseKey(key);
    return status == ERROR_SUCCESS;
}

bool DeleteMediaPresetFromRegistry(const std::wstring& name,
                                   const wchar_t* registryPath = kMediaPresetsRegistryPath) {
    if (!IsValidMediaPresetName(name)) return false;
    HKEY key = nullptr;
    LONG status = RegOpenKeyExW(HKEY_CURRENT_USER, registryPath, 0, KEY_SET_VALUE, &key);
    if (status == ERROR_FILE_NOT_FOUND) return true;
    if (status != ERROR_SUCCESS) return false;
    status = RegDeleteValueW(key, name.c_str());
    RegCloseKey(key);
    return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
}

bool VerifyMediaPresetStorage() {
    RegDeleteTreeW(HKEY_CURRENT_USER, kMediaPresetsTestRegistryPath);
    const bool saved = SaveMediaPresetToRegistry(L"CI-Asymmetric-Width-Feed", 123, 4567,
                                                  kMediaPresetsTestRegistryPath);
    std::vector<MEDIA_PRESET> loaded;
    const bool read = saved && LoadMediaPresetsFromRegistry(loaded, kMediaPresetsTestRegistryPath);
    const bool matched = read && loaded.size() == 1 &&
        loaded[0].name == L"CI-Asymmetric-Width-Feed" &&
        loaded[0].widthMm == 123 && loaded[0].lengthMm == 4567;
    const bool deleted = DeleteMediaPresetFromRegistry(L"CI-Asymmetric-Width-Feed",
                                                         kMediaPresetsTestRegistryPath);
    RegDeleteTreeW(HKEY_CURRENT_USER, kMediaPresetsTestRegistryPath);
    return matched && deleted;
}

void ApplyRtl(HWND dialog, bool rtl) {
    LONG_PTR style = GetWindowLongPtrW(dialog, GWL_EXSTYLE);
    if (rtl) style |= WS_EX_LAYOUTRTL | WS_EX_RTLREADING;
    else style &= ~(static_cast<LONG_PTR>(WS_EX_LAYOUTRTL) | static_cast<LONG_PTR>(WS_EX_RTLREADING));
    SetWindowLongPtrW(dialog, GWL_EXSTYLE, style);
    SetWindowPos(dialog, nullptr, 0, 0, 0, 0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

void SetControlText(HWND dialog, int id, const wchar_t* text);

void SetMediaSummary(HWND dialog, const PAGE_CONTEXT* context) {
    if (!context) return;
    wchar_t text[96]{};
    StringCchPrintfW(text, _countof(text), L"%lu \u00d7 %lu mm",
        static_cast<unsigned long>(context->pendingWidthMm),
        static_cast<unsigned long>(context->pendingLengthMm));
    SetControlText(dialog, IDC_MEDIA_CURRENT, text);
}

void SetDeviceText(HWND dialog, int id, const std::wstring& value) {
    HWND control = GetDlgItem(dialog, id);
    if (control) SetWindowTextW(control, value.c_str());
}

void EnsureBrushes() {
    if (!g_whiteBrush) g_whiteBrush = CreateSolidBrush(RGB(255,255,255));
    if (!g_navyBrush) g_navyBrush = CreateSolidBrush(RGB(19, 41, 67));
    if (!g_editBrush) g_editBrush = CreateSolidBrush(RGB(247,250,253));
}

void ReadConfiguredDefaultMedia(DWORD& widthMm, DWORD& feedLengthMm) noexcept {
    widthMm = kDefaultWidthMm;
    feedLengthMm = kDefaultLengthMm;

    wchar_t programData[MAX_PATH]{};
    const DWORD programDataLength = GetEnvironmentVariableW(
        L"ProgramData", programData, ARRAYSIZE(programData));
    if (programDataLength == 0 || programDataLength >= ARRAYSIZE(programData))
        return;

    std::wstring settingsPath(programData, programDataLength);
    if (!settingsPath.empty() && settingsPath.back() != L'\\')
        settingsPath.push_back(L'\\');
    settingsPath += L"HOSACO\\HC-630\\settings.ini";

    // The Control Center replaces settings.ini atomically with File.Move.
    // Invalidate the Win32 profile API cache so a newly saved preset is not
    // shadowed by values read before the file replacement.
    WritePrivateProfileStringW(nullptr, nullptr, nullptr, settingsPath.c_str());

    const UINT configuredWidth = GetPrivateProfileIntW(
        L"Media", L"WidthMm", kDefaultWidthMm, settingsPath.c_str());
    const UINT configuredLength = GetPrivateProfileIntW(
        L"Media", L"LengthMm", kDefaultLengthMm, settingsPath.c_str());

    // The Control Center writes these exact keys when the operator saves a
    // media profile. Consume them when a new job DEVMODE is initialized so the
    // saved Width X / Feed Length Y become the starting size in Printer
    // Properties. The user can still override the values for this one job.
    if (configuredWidth >= static_cast<UINT>(kMinWidthMm) &&
        configuredWidth <= static_cast<UINT>(kMaxWidthMm) &&
        configuredLength >= static_cast<UINT>(kMinLengthMm) &&
        configuredLength <= static_cast<UINT>(kMaxLengthMm)) {
        widthMm = configuredWidth;
        feedLengthMm = configuredLength;
    }
}

void SetDefaults(HOSACO_PRIVATE_DEVMODE& s) {
    ZeroMemory(&s, sizeof(s));
    s.header.dwSize = sizeof(s);
    s.header.dwSignature = kSignature;
    s.header.dwVersion = kVersion;
    ReadConfiguredDefaultMedia(s.mediaWidthMm, s.mediaLengthMm);
    s.marginMm = 0; // no hidden page inset; X/Y offsets are relative to the current head origin
    s.offsetXmm = 0;
    s.offsetYmm = 0;
    s.rotationDegrees = 0;
    s.placementMode = 0;
    s.materialProfile = 0;
    s.mirrorWidth = 0;
}

bool VerifyConfiguredDefaultMediaRoundTrip() noexcept {
    wchar_t programData[MAX_PATH]{};
    const DWORD programDataLength = GetEnvironmentVariableW(
        L"ProgramData", programData, ARRAYSIZE(programData));
    if (programDataLength == 0 || programDataLength >= ARRAYSIZE(programData))
        return false;

    std::wstring directory(programData, programDataLength);
    if (!directory.empty() && directory.back() != L'\\')
        directory.push_back(L'\\');
    directory += L"HOSACO";
    if (!CreateDirectoryW(directory.c_str(), nullptr) &&
        GetLastError() != ERROR_ALREADY_EXISTS)
        return false;
    directory += L"\\HC-630";
    if (!CreateDirectoryW(directory.c_str(), nullptr) &&
        GetLastError() != ERROR_ALREADY_EXISTS)
        return false;

    const std::wstring settingsPath = directory + L"\\settings.ini";
    const std::wstring backupPath = settingsPath + L".hosaco-verify-backup";
    const DWORD existingAttributes = GetFileAttributesW(settingsPath.c_str());
    const bool hadOriginal = existingAttributes != INVALID_FILE_ATTRIBUTES;
    if (hadOriginal && !CopyFileW(settingsPath.c_str(), backupPath.c_str(), FALSE))
        return false;

    auto writeSettings = [&](const char* contents, DWORD byteCount) noexcept -> bool {
        HANDLE file = CreateFileW(settingsPath.c_str(), GENERIC_WRITE, 0, nullptr,
            CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (file == INVALID_HANDLE_VALUE) return false;
        DWORD written = 0;
        const bool ok = WriteFile(file, contents, byteCount, &written, nullptr) &&
            written == byteCount && FlushFileBuffers(file);
        CloseHandle(file);
        return ok;
    };

    constexpr char firstSettings[] =
        "[Media]\r\n"
        "WidthMm=123\r\n"
        "LengthMm=4567\r\n";
    constexpr char updatedSettings[] =
        "[Media]\r\n"
        "WidthMm=321\r\n"
        "LengthMm=4000\r\n";

    const bool firstWrite = writeSettings(
        firstSettings, static_cast<DWORD>(sizeof(firstSettings) - 1));
    HOSACO_PRIVATE_DEVMODE firstDefaults{};
    if (firstWrite) SetDefaults(firstDefaults);

    // Replace the file as the Control Center does and verify that the
    // subsequent DEVMODE initialization observes the new values, not cache.
    const bool secondWrite = firstWrite && writeSettings(
        updatedSettings, static_cast<DWORD>(sizeof(updatedSettings) - 1));
    HOSACO_PRIVATE_DEVMODE updatedDefaults{};
    if (secondWrite) SetDefaults(updatedDefaults);

    const bool valuesMatch = firstDefaults.mediaWidthMm == 123 &&
        firstDefaults.mediaLengthMm == 4567 &&
        updatedDefaults.mediaWidthMm == 321 &&
        updatedDefaults.mediaLengthMm == 4000;
    const bool wrote = firstWrite && secondWrite;

    bool restored = false;
    if (hadOriginal) {
        restored = MoveFileExW(backupPath.c_str(), settingsPath.c_str(),
            MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != FALSE;
    } else {
        restored = DeleteFileW(settingsPath.c_str()) != FALSE ||
            GetLastError() == ERROR_FILE_NOT_FOUND;
    }
    // Discard any profile-API cache entry for the temporary CI contents.
    WritePrivateProfileStringW(nullptr, nullptr, nullptr, settingsPath.c_str());
    return wrote && valuesMatch && restored;
}

bool ValidateSettings(const HOSACO_PRIVATE_DEVMODE& s) {
    return s.header.dwSignature == kSignature &&
           s.mediaWidthMm >= kMinWidthMm && s.mediaWidthMm <= kMaxWidthMm &&
           s.mediaLengthMm >= kMinLengthMm && s.mediaLengthMm <= kMaxLengthMm &&
           s.marginMm <= kMaxMarginMm &&
           s.offsetXmm >= -kMaxOffsetMm && s.offsetXmm <= kMaxOffsetMm &&
           s.offsetYmm >= -kMaxOffsetMm && s.offsetYmm <= kMaxOffsetMm &&
           (s.rotationDegrees == 0 || s.rotationDegrees == 90) &&
           s.placementMode <= 2 && s.materialProfile <= 4 &&
           s.mirrorWidth <= 1;
}

// DEVMODEW stores custom paper axes as signed SHORT values in tenths
// of a millimetre (maximum 3276 mm). Long HC-630 rolls use a named Windows
// printer form instead; FORM_INFO_1 stores the exact SIZEL in thousandths-mm.
constexpr DWORD kMaximumPublicDevmodeDimensionMm = 3276;
constexpr wchar_t kLongRollFormVersion[] = L"V162";

std::wstring BuildLongRollFormName(DWORD widthMm, DWORD lengthMm) {
    return L"HC630_" + std::to_wstring(widthMm) + L"x" +
        std::to_wstring(lengthMm) + L"_" + kLongRollFormVersion;
}

bool EnsureLongRollUserForm(HANDLE printer, DWORD widthMm, DWORD lengthMm,
                            const std::wstring& formName) noexcept {
    if (!printer || formName.empty() || formName.size() >= CCHFORMNAME)
        return false;

    const LONG width = static_cast<LONG>(widthMm * 1000u);
    const LONG length = static_cast<LONG>(lengthMm * 1000u);
    FORM_INFO_1W requested{};
    requested.Flags = FORM_USER;
    requested.pName = const_cast<LPWSTR>(formName.c_str());
    requested.Size.cx = width;
    requested.Size.cy = length;
    requested.ImageableArea.left = 0;
    requested.ImageableArea.top = 0;
    requested.ImageableArea.right = width;
    requested.ImageableArea.bottom = length;

    if (AddFormW(printer, 1, reinterpret_cast<LPBYTE>(&requested)))
        return true;

    const DWORD addError = GetLastError();
    if (addError != ERROR_FILE_EXISTS && addError != ERROR_ALREADY_EXISTS) {
        wchar_t message[256]{};
        StringCchPrintfW(message, ARRAYSIZE(message),
            L"AddForm failed for %s (%lu x %lu mm): error %lu",
            formName.c_str(), static_cast<unsigned long>(widthMm),
            static_cast<unsigned long>(lengthMm), addError);
        TraceOemUi(message);
        return false;
    }

    // A matching named form may already exist for this user. Verify its exact
    // physical size before trusting it; never reuse a same-name stale form.
    DWORD needed = 0;
    SetLastError(ERROR_SUCCESS);
    GetFormW(printer, const_cast<LPWSTR>(formName.c_str()), 1, nullptr, 0, &needed);
    if (GetLastError() != ERROR_INSUFFICIENT_BUFFER ||
        needed < sizeof(FORM_INFO_1W) || needed > 1024 * 1024) {
        TraceOemUi(L"GetForm size query failed for an existing HOSACO long-roll form.");
        return false;
    }
    std::vector<BYTE> buffer(needed);
    if (!GetFormW(printer, const_cast<LPWSTR>(formName.c_str()), 1,
                  buffer.data(), needed, &needed)) {
        TraceOemUi(L"GetForm failed while verifying an existing HOSACO long-roll form.");
        return false;
    }
    const auto* existing = reinterpret_cast<const FORM_INFO_1W*>(buffer.data());
    const bool matches = existing->pName &&
        _wcsicmp(existing->pName, formName.c_str()) == 0 &&
        existing->Size.cx == width && existing->Size.cy == length &&
        existing->ImageableArea.left == 0 && existing->ImageableArea.top == 0 &&
        existing->ImageableArea.right == width && existing->ImageableArea.bottom == length;
    if (!matches) TraceOemUi(L"Existing HOSACO long-roll form has mismatched dimensions; refusing to reuse it.");
    return matches;
}

bool ApplyMediaSizeToPublicDevmode(DEVMODEW* publicMode,
                                   const HOSACO_PRIVATE_DEVMODE& settings,
                                   HANDLE printer = nullptr) {
    if (!publicMode) return false;

    if (settings.mediaLengthMm > kMaximumPublicDevmodeDimensionMm) {
        const std::wstring formName = BuildLongRollFormName(
            settings.mediaWidthMm, settings.mediaLengthMm);
        if (printer && !EnsureLongRollUserForm(
                printer, settings.mediaWidthMm, settings.mediaLengthMm, formName))
            return false;

        publicMode->dmFields &= ~(DM_PAPERSIZE | DM_PAPERWIDTH | DM_PAPERLENGTH);
        publicMode->dmFields |= DM_FORMNAME;
        publicMode->dmPaperSize = 0;
        publicMode->dmPaperWidth = 0;
        publicMode->dmPaperLength = 0;
        if (FAILED(StringCchCopyW(publicMode->dmFormName,
                ARRAYSIZE(publicMode->dmFormName), formName.c_str())))
            return false;

        wchar_t message[224]{};
        StringCchPrintfW(message, ARRAYSIZE(message),
            L"Long-roll DEVMODE uses named form %s (%lu x %lu mm)",
            formName.c_str(), static_cast<unsigned long>(settings.mediaWidthMm),
            static_cast<unsigned long>(settings.mediaLengthMm));
        TraceOemUi(message);
        return true;
    }

    publicMode->dmFields &= ~DM_FORMNAME;
    publicMode->dmFormName[0] = L'\0';
    publicMode->dmPaperSize = DMPAPER_USER;
    if (settings.mediaWidthMm <= kMaximumPublicDevmodeDimensionMm) {
        publicMode->dmFields |= DM_PAPERWIDTH;
        publicMode->dmPaperWidth = static_cast<SHORT>(settings.mediaWidthMm * 10);
    } else {
        publicMode->dmFields &= ~DM_PAPERWIDTH;
    }
    publicMode->dmFields |= DM_PAPERLENGTH;
    publicMode->dmPaperLength = static_cast<SHORT>(settings.mediaLengthMm * 10);

    wchar_t trace[320]{};
    StringCchPrintfW(trace, ARRAYSIZE(trace),
        L"ApplyMediaSizeToPublicDevmode regular: settings=%lu x %lu mm; dmSize=%u; dmDriverExtra=%u; dmFields=0x%08lX; paperSize=%d; paperWidth=%d; paperLength=%d",
        static_cast<unsigned long>(settings.mediaWidthMm),
        static_cast<unsigned long>(settings.mediaLengthMm),
        publicMode->dmSize, publicMode->dmDriverExtra,
        static_cast<unsigned long>(publicMode->dmFields),
        publicMode->dmPaperSize, publicMode->dmPaperWidth, publicMode->dmPaperLength);
    TraceOemUi(trace);
    return true;
}

void CopySettings(HOSACO_PRIVATE_DEVMODE* destination, const HOSACO_PRIVATE_DEVMODE* source) {
    if (!destination) return;
    if (source && source->header.dwSignature == kSignature && ValidateSettings(*source)) {
        *destination = *source;
        destination->header.dwSize = sizeof(*destination);
        destination->header.dwVersion = kVersion;
    } else {
        SetDefaults(*destination);
    }
}

std::wstring ReadElementText(IXMLDOMNode* node) {
    if (!node) return {};
    BSTR text = nullptr;
    if (FAILED(node->get_text(&text)) || !text) return {};
    std::wstring result(text, SysStringLen(text));
    SysFreeString(text);
    return result;
}

std::wstring ReadElementAttribute(IXMLDOMElement* element, const wchar_t* name) {
    if (!element) return {};
    VARIANT value;
    VariantInit(&value);
    BSTR attributeName = SysAllocString(name);
    if (!attributeName) return {};
    HRESULT hr = element->getAttribute(attributeName, &value);
    SysFreeString(attributeName);
    if (FAILED(hr) || value.vt == VT_EMPTY || value.vt == VT_NULL) {
        VariantClear(&value);
        return {};
    }
    VARIANT converted;
    VariantInit(&converted);
    std::wstring result;
    if (SUCCEEDED(VariantChangeType(&converted, &value, 0, VT_BSTR)) && converted.bstrVal)
        result.assign(converted.bstrVal, SysStringLen(converted.bstrVal));
    VariantClear(&converted);
    VariantClear(&value);
    return result;
}

HRESULT FindNamespacePrefix(IXMLDOMDocument2* document, const wchar_t* namespaceUri,
                           std::wstring& prefix) {
    if (!document || !namespaceUri) return E_POINTER;
    prefix.clear();

    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    IXMLDOMNamedNodeMap* attributes = nullptr;
    hr = root->get_attributes(&attributes);
    root->Release();
    if (FAILED(hr) || !attributes) return FAILED(hr) ? hr : E_FAIL;

    long count = 0;
    hr = attributes->get_length(&count);
    if (FAILED(hr)) {
        attributes->Release();
        return hr;
    }

    bool hasDefaultNamespace = false;
    bool foundPrefix = false;
    for (long i = 0; i < count; ++i) {
        IXMLDOMNode* attribute = nullptr;
        if (FAILED(attributes->get_item(i, &attribute)) || !attribute) continue;

        BSTR rawName = nullptr;
        HRESULT nameHr = attribute->get_nodeName(&rawName);
        VARIANT rawValue;
        VariantInit(&rawValue);
        HRESULT valueHr = attribute->get_nodeValue(&rawValue);

        std::wstring attributeName;
        if (SUCCEEDED(nameHr) && rawName)
            attributeName.assign(rawName, SysStringLen(rawName));
        if (rawName) SysFreeString(rawName);

        std::wstring attributeValue;
        if (SUCCEEDED(valueHr)) {
            VARIANT converted;
            VariantInit(&converted);
            if (SUCCEEDED(VariantChangeType(&converted, &rawValue, 0, VT_BSTR)) &&
                converted.bstrVal) {
                attributeValue.assign(converted.bstrVal, SysStringLen(converted.bstrVal));
            }
            VariantClear(&converted);
        }
        VariantClear(&rawValue);

        if (attributeValue == namespaceUri) {
            if (attributeName.rfind(L"xmlns:", 0) == 0) {
                prefix = attributeName.substr(6);
                foundPrefix = !prefix.empty();
                attribute->Release();
                if (foundPrefix) break;
            } else if (attributeName == L"xmlns") {
                hasDefaultNamespace = true;
            }
        }
        attribute->Release();
    }
    attributes->Release();

    if (foundPrefix) return S_OK;
    // QueryDeviceDefaultNamespace requires the core driver to publish a usable
    // namespace prefix. Do not invent a private prefix in the OEM plug-in.
    UNREFERENCED_PARAMETER(hasDefaultNamespace);
    return HRESULT_FROM_WIN32(ERROR_NOT_FOUND);
}

HRESULT BuildQualifiedName(IXMLDOMDocument2* document, const wchar_t* namespaceUri,
                           const wchar_t* localName, std::wstring& qualifiedName) {
    if (!localName || !*localName) return E_INVALIDARG;
    std::wstring prefix;
    HRESULT hr = FindNamespacePrefix(document, namespaceUri, prefix);
    if (FAILED(hr)) return hr;
    qualifiedName = prefix;
    qualifiedName += L":";
    qualifiedName += localName;
    return S_OK;
}

HRESULT ResolveNamespaceForQualifiedName(IXMLDOMDocument2* document, const wchar_t* qualifiedName,
                                         std::wstring& namespaceUri) {
    if (!document || !qualifiedName) return E_POINTER;
    namespaceUri.clear();

    const std::wstring name(qualifiedName);
    const auto colon = name.find(L':');
    if (colon == std::wstring::npos) return S_OK;

    const std::wstring prefix = name.substr(0, colon);
    std::wstring declarationName = L"xmlns:";
    declarationName += prefix;

    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;
    namespaceUri = ReadElementAttribute(root, declarationName.c_str());
    root->Release();
    return namespaceUri.empty() ? HRESULT_FROM_WIN32(ERROR_NOT_FOUND) : S_OK;
}

HRESULT SetElementAttribute(IXMLDOMDocument2* document, IXMLDOMElement* element,
                            const wchar_t* attributeName, const wchar_t* attributeValue) {
    if (!document || !element || !attributeName || !attributeValue) return E_POINTER;

    const std::wstring name(attributeName);
    const auto colon = name.find(L':');
    BSTR value = SysAllocString(attributeValue);
    if (!value) return E_OUTOFMEMORY;

    if (colon == std::wstring::npos) {
        BSTR attr = SysAllocString(attributeName);
        if (!attr) {
            SysFreeString(value);
            return E_OUTOFMEMORY;
        }
        VARIANT v;
        VariantInit(&v);
        v.vt = VT_BSTR;
        v.bstrVal = value;
        HRESULT hr = element->setAttribute(attr, v);
        SysFreeString(attr);
        VariantClear(&v);
        return hr;
    }

    std::wstring namespaceUri;
    HRESULT hr = ResolveNamespaceForQualifiedName(document, attributeName, namespaceUri);
    if (FAILED(hr)) {
        SysFreeString(value);
        return hr;
    }

    BSTR attrName = SysAllocString(attributeName);
    BSTR attrNamespace = SysAllocString(namespaceUri.c_str());
    if (!attrName || !attrNamespace) {
        if (attrName) SysFreeString(attrName);
        if (attrNamespace) SysFreeString(attrNamespace);
        SysFreeString(value);
        return E_OUTOFMEMORY;
    }

    VARIANT nodeType;
    VariantInit(&nodeType);
    nodeType.vt = VT_I4;
    nodeType.lVal = NODE_ATTRIBUTE;
    IXMLDOMNode* rawAttribute = nullptr;
    hr = document->createNode(nodeType, attrName, attrNamespace, &rawAttribute);
    SysFreeString(attrName);
    SysFreeString(attrNamespace);

    IXMLDOMAttribute* createdAttribute = nullptr;
    if (SUCCEEDED(hr) && rawAttribute) {
        hr = rawAttribute->QueryInterface(
            IID_IXMLDOMAttribute, reinterpret_cast<void**>(&createdAttribute));
    } else if (SUCCEEDED(hr)) {
        hr = E_FAIL;
    }
    if (rawAttribute) rawAttribute->Release();

    if (SUCCEEDED(hr) && createdAttribute) hr = createdAttribute->put_text(value);
    SysFreeString(value);

    IXMLDOMAttribute* replacedAttribute = nullptr;
    if (SUCCEEDED(hr) && createdAttribute)
        hr = element->setAttributeNode(createdAttribute, &replacedAttribute);
    if (replacedAttribute) replacedAttribute->Release();
    if (createdAttribute) createdAttribute->Release();
    return hr;
}

std::wstring LocalKeyword(const std::wstring& name) {
    const auto colon = name.find_last_of(L':');
    return colon == std::wstring::npos ? name : name.substr(colon + 1);
}

IXMLDOMElement* FindFeature(IXMLDOMDocument2* document, const wchar_t* featureName) {
    if (!document) return nullptr;
    BSTR tag = SysAllocString(L"psf:Feature");
    if (!tag) return nullptr;
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = document->getElementsByTagName(tag, &list);
    SysFreeString(tag);
    if (FAILED(hr) || !list) return nullptr;
    long count = 0;
    list->get_length(&count);
    IXMLDOMElement* found = nullptr;
    for (long i = 0; i < count && !found; ++i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), featureName) == 0) {
                found = element;
            } else {
                element->Release();
            }
        }
        node->Release();
    }
    list->Release();
    return found;
}

void RemoveFeature(IXMLDOMDocument2* document, const wchar_t* featureName) {
    IXMLDOMElement* element = FindFeature(document, featureName);
    if (!element) return;
    IXMLDOMNode* parent = nullptr;
    if (SUCCEEDED(element->get_parentNode(&parent)) && parent) {
        IXMLDOMNode* removed = nullptr;
        parent->removeChild(element, &removed);
        if (removed) removed->Release();
        parent->Release();
    }
    element->Release();
}

HRESULT CreateElement(IXMLDOMDocument2* document, const wchar_t* name, const wchar_t* attribute,
                      const wchar_t* attributeValue, const wchar_t* text, IXMLDOMElement** output) {
    if (!document || !name || !output) return E_POINTER;
    *output = nullptr;

    std::wstring namespaceUri;
    HRESULT hr = ResolveNamespaceForQualifiedName(document, name, namespaceUri);
    if (FAILED(hr)) return hr;

    BSTR elementName = SysAllocString(name);
    BSTR elementNamespace = SysAllocString(namespaceUri.c_str());
    if (!elementName || !elementNamespace) {
        if (elementName) SysFreeString(elementName);
        if (elementNamespace) SysFreeString(elementNamespace);
        return E_OUTOFMEMORY;
    }

    VARIANT nodeType;
    VariantInit(&nodeType);
    nodeType.vt = VT_I4;
    nodeType.lVal = NODE_ELEMENT;
    IXMLDOMNode* rawElement = nullptr;
    hr = document->createNode(nodeType, elementName, elementNamespace, &rawElement);
    SysFreeString(elementName);
    SysFreeString(elementNamespace);

    if (SUCCEEDED(hr) && rawElement) {
        hr = rawElement->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(output));
    } else if (SUCCEEDED(hr)) {
        hr = E_FAIL;
    }
    if (rawElement) rawElement->Release();
    if (FAILED(hr) || !*output) return FAILED(hr) ? hr : E_FAIL;

    if (attribute && attributeValue) {
        hr = SetElementAttribute(document, *output, attribute, attributeValue);
        if (FAILED(hr)) {
            (*output)->Release();
            *output = nullptr;
            return hr;
        }
    }

    if (text) {
        BSTR value = SysAllocString(text);
        if (!value) {
            (*output)->Release();
            *output = nullptr;
            return E_OUTOFMEMORY;
        }
        hr = (*output)->put_text(value);
        SysFreeString(value);
        if (FAILED(hr)) {
            (*output)->Release();
            *output = nullptr;
            return hr;
        }
    }
    return S_OK;
}

HRESULT AppendChild(IXMLDOMNode* parent, IXMLDOMNode* child) {
    if (!parent || !child) return E_POINTER;
    IXMLDOMNode* appended = nullptr;
    HRESULT hr = parent->appendChild(child, &appended);
    if (appended) appended->Release();
    return hr;
}

HRESULT AppendScoredProperty(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                             const wchar_t* name, const std::wstring& value) {
    IXMLDOMElement* property = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ScoredProperty", L"name", name, nullptr, &property);
    if (FAILED(hr)) return hr;
    IXMLDOMElement* val = nullptr;
    hr = CreateElement(document, L"psf:Value", nullptr, nullptr, value.c_str(), &val);
    // Print Schema requires a typed Value. Without xsi:type, the private
    // HC630Settings Feature is rejected by the print pipeline even though
    // the XML DOM mutation itself returns S_OK.
    if (SUCCEEDED(hr)) hr = SetElementAttribute(document, val, L"xsi:type", L"xsd:integer");
    if (SUCCEEDED(hr)) hr = AppendChild(property, val);
    if (val) val->Release();
    if (SUCCEEDED(hr)) hr = AppendChild(parent, property);
    property->Release();
    return hr;
}

HRESULT AppendIntegerParameterInit(IXMLDOMDocument2* document, IXMLDOMNode* root,
                                   const wchar_t* name, long long value) {
    IXMLDOMElement* init = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ParameterInit", L"name", name, nullptr, &init);
    if (SUCCEEDED(hr)) {
        const std::wstring numeric = std::to_wstring(value);
        IXMLDOMElement* nodeValue = nullptr;
        hr = CreateElement(document, L"psf:Value", L"xsi:type", L"xsd:integer", numeric.c_str(), &nodeValue);
        if (SUCCEEDED(hr)) hr = AppendChild(init, nodeValue);
        if (nodeValue) nodeValue->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(root, init);
    }
    if (init) init->Release();
    return hr;
}

HRESULT AppendPrivateParameterReference(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                                        const wchar_t* scoredName, const wchar_t* parameterName) {
    IXMLDOMElement* scored = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ScoredProperty", L"name", scoredName, nullptr, &scored);
    if (SUCCEEDED(hr)) {
        IXMLDOMElement* reference = nullptr;
        hr = CreateElement(document, L"psf:ParameterRef", L"name", parameterName, nullptr, &reference);
        if (SUCCEEDED(hr)) hr = AppendChild(scored, reference);
        if (reference) reference->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(parent, scored);
    }
    if (scored) scored->Release();
    return hr;
}

HRESULT RemoveParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName);

HRESULT SetPrivateTicketFeature(IXMLDOMDocument2* document, const HOSACO_PRIVATE_DEVMODE& s) {
    if (!document) return E_POINTER;
    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    std::wstring featureName;
    hr = BuildQualifiedName(document, kPrivateNamespace, kPrivateFeatureLocalName, featureName);
    if (FAILED(hr)) {
        root->Release();
        TraceOemUi(L"SetPrivateTicketFeature: core PrintTicket namespace prefix was not available.");
        return hr;
    }

    std::wstring propertyPrefix;
    hr = FindNamespacePrefix(document, kPrivateNamespace, propertyPrefix);
    if (FAILED(hr)) {
        root->Release();
        return hr;
    }

    RemoveFeature(document, featureName.c_str());
    IXMLDOMElement* feature = nullptr;
    IXMLDOMElement* option = nullptr;
    hr = CreateElement(document, L"psf:Feature", L"name", featureName.c_str(), nullptr, &feature);
    std::wstring optionName = propertyPrefix + L":Default";
    if (SUCCEEDED(hr))
        hr = CreateElement(document, L"psf:Option", L"name", optionName.c_str(), nullptr, &option);

    auto appendParameter = [&](const wchar_t* propertyLocal, long long value) -> HRESULT {
        const std::wstring propertyName = propertyPrefix + L":" + propertyLocal;
        const std::wstring parameterLocal = std::wstring(kPrivateParameterPrefix) + propertyLocal;
        const std::wstring parameterName = propertyPrefix + L":" + parameterLocal;
        HRESULT result = RemoveParameterInit(document, parameterName.c_str());
        if (SUCCEEDED(result)) result = AppendIntegerParameterInit(document, root, parameterName.c_str(), value);
        if (SUCCEEDED(result)) result = AppendPrivateParameterReference(document, option,
            propertyName.c_str(), parameterName.c_str());
        return result;
    };

    if (SUCCEEDED(hr)) hr = appendParameter(L"MediaWidthMm", s.mediaWidthMm);
    if (SUCCEEDED(hr)) hr = appendParameter(L"MediaLengthMm", s.mediaLengthMm);
    if (SUCCEEDED(hr)) hr = appendParameter(L"MarginMm", s.marginMm);
    if (SUCCEEDED(hr)) hr = appendParameter(L"OffsetXmm", s.offsetXmm);
    if (SUCCEEDED(hr)) hr = appendParameter(L"OffsetYmm", s.offsetYmm);
    if (SUCCEEDED(hr)) hr = appendParameter(L"RotationDegrees", s.rotationDegrees);
    if (SUCCEEDED(hr)) hr = appendParameter(L"PlacementMode", s.placementMode);
    if (SUCCEEDED(hr)) hr = appendParameter(L"MaterialProfile", s.materialProfile);
    if (SUCCEEDED(hr)) hr = appendParameter(L"MirrorWidth", s.mirrorWidth);
    if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
    if (SUCCEEDED(hr)) hr = AppendChild(root, feature);
    if (option) option->Release();
    if (feature) feature->Release();
    root->Release();
    return hr;
}

bool ReadIntegerParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName, long long& value) {
    if (!document || !parameterName) return false;
    BSTR tag = SysAllocString(L"psf:ParameterInit");
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = tag ? document->getElementsByTagName(tag, &list) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    if (FAILED(hr) || !list) return false;
    long count = 0;
    list->get_length(&count);
    bool found = false;
    for (long i = 0; i < count && !found; ++i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), parameterName) == 0) {
                BSTR valueTag = SysAllocString(L"psf:Value");
                IXMLDOMNodeList* values = nullptr;
                if (valueTag) element->getElementsByTagName(valueTag, &values);
                if (valueTag) SysFreeString(valueTag);
                if (values) {
                    IXMLDOMNode* valueNode = nullptr;
                    if (SUCCEEDED(values->get_item(0, &valueNode)) && valueNode) {
                        const std::wstring text = ReadElementText(valueNode);
                        wchar_t* end = nullptr;
                        const long long parsed = _wcstoi64(text.c_str(), &end, 10);
                        if (end != text.c_str() && end && *end == L'\0') {
                            value = parsed;
                            found = true;
                        }
                        valueNode->Release();
                    }
                    values->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
    return found;
}

bool ReadPrivateTicketFeature(IXMLDOMDocument2* document, HOSACO_PRIVATE_DEVMODE& s) {
    std::wstring featureName;
    std::wstring prefix;
    if (FAILED(BuildQualifiedName(document, kPrivateNamespace, kPrivateFeatureLocalName, featureName)) ||
        FAILED(FindNamespacePrefix(document, kPrivateNamespace, prefix)))
        return false;
    IXMLDOMElement* feature = FindFeature(document, featureName.c_str());
    if (!feature) return false;
    feature->Release();

    auto read = [&](const wchar_t* propertyLocal, long long& value) -> bool {
        const std::wstring parameterName = prefix + L":" + kPrivateParameterPrefix + propertyLocal;
        const bool found = ReadIntegerParameterInit(document, parameterName.c_str(), value);
        if (!found) {
            wchar_t trace[192]{};
            if (SUCCEEDED(StringCchPrintfW(trace, ARRAYSIZE(trace),
                L"ReadPrivateTicketFeature missing or invalid ParameterInit: %s", parameterName.c_str())))
                TraceOemUi(trace);
        }
        return found;
    };
    long long value = 0;
    if (!read(L"MediaWidthMm", value)) return false;
    s.mediaWidthMm = static_cast<DWORD>(value);
    if (!read(L"MediaLengthMm", value)) return false;
    s.mediaLengthMm = static_cast<DWORD>(value);
    if (!read(L"MarginMm", value)) return false;
    s.marginMm = static_cast<DWORD>(value);
    if (!read(L"OffsetXmm", value)) return false;
    s.offsetXmm = static_cast<LONG>(value);
    if (!read(L"OffsetYmm", value)) return false;
    s.offsetYmm = static_cast<LONG>(value);
    if (!read(L"RotationDegrees", value)) return false;
    s.rotationDegrees = static_cast<DWORD>(value);
    if (!read(L"PlacementMode", value)) return false;
    s.placementMode = static_cast<DWORD>(value);
    if (!read(L"MaterialProfile", value)) return false;
    s.materialProfile = static_cast<DWORD>(value);
    if (!read(L"MirrorWidth", value)) return false;
    s.mirrorWidth = static_cast<DWORD>(value);
    const bool settingsValid = ValidateSettings(s);
    if (!settingsValid)
        TraceOemUi(L"ReadPrivateTicketFeature rejected the private settings values as out of range.");
    return settingsValid;
}

HRESULT AppendCustomMediaOption(IXMLDOMDocument2* document, IXMLDOMElement* feature,
                                DWORD widthMm, DWORD lengthMm) {
    if (!document || !feature) return E_POINTER;
    IXMLDOMElement* option = nullptr;
    HRESULT hr = CreateElement(document, L"psf:Option", L"name", L"psk:CustomMediaSize", nullptr, &option);
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, option, L"psk:MediaSizeWidth", std::to_wstring(widthMm * 1000));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, option, L"psk:MediaSizeHeight", std::to_wstring(lengthMm * 1000));
    if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
    if (option) option->Release();
    return hr;
}

HRESULT EnsureCustomMediaCapability(IXMLDOMDocument2* capabilities, DWORD widthMm, DWORD lengthMm) {
    if (!capabilities) return E_POINTER;
    BSTR tag = SysAllocString(L"psf:Feature");
    IXMLDOMNodeList* features = nullptr;
    HRESULT hr = tag ? capabilities->getElementsByTagName(tag, &features) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    IXMLDOMElement* pageFeature = nullptr;
    if (SUCCEEDED(hr) && features) {
        long count = 0;
        features->get_length(&count);
        for (long i = 0; i < count && !pageFeature; ++i) {
            IXMLDOMNode* node = nullptr;
            if (SUCCEEDED(features->get_item(i, &node)) && node) {
                IXMLDOMElement* element = nullptr;
                if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
                    if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), L"psk:PageMediaSize") == 0)
                        pageFeature = element;
                    else
                        element->Release();
                }
                node->Release();
            }
        }
    }
    if (features) features->Release();
    if (!pageFeature) {
        IXMLDOMElement* root = nullptr;
        hr = capabilities->get_documentElement(&root);
        if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;
        hr = CreateElement(capabilities, L"psf:Feature", L"name", L"psk:PageMediaSize", nullptr, &pageFeature);
        if (SUCCEEDED(hr)) hr = AppendChild(root, pageFeature);
        root->Release();
    }
    if (SUCCEEDED(hr) && pageFeature) {
        // Keep Unidrv's standard media options and add a job-specific custom option.
        hr = AppendCustomMediaOption(capabilities, pageFeature, widthMm, lengthMm);
    }
    if (pageFeature) pageFeature->Release();
    return hr;
}

HRESULT AppendCapabilityProperty(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                                  const wchar_t* propertyName, const wchar_t* valueType,
                                  const wchar_t* valueText) {
    IXMLDOMElement* property = nullptr;
    HRESULT hr = CreateElement(document, L"psf:Property", L"name", propertyName, nullptr, &property);
    IXMLDOMElement* value = nullptr;
    if (SUCCEEDED(hr))
        hr = CreateElement(document, L"psf:Value", L"xsi:type", valueType, valueText, &value);
    if (SUCCEEDED(hr)) hr = AppendChild(property, value);
    if (value) value->Release();
    if (SUCCEEDED(hr)) hr = AppendChild(parent, property);
    if (property) property->Release();
    return hr;
}

HRESULT AppendIntegerParameterDefinition(IXMLDOMDocument2* document, IXMLDOMNode* root,
                                         const wchar_t* name, const wchar_t* unit,
                                         long long minimum, long long maximum, long long defaultValue) {
    IXMLDOMElement* definition = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ParameterDef", L"name", name, nullptr, &definition);
    auto append = [&](const wchar_t* property, const wchar_t* type, const std::wstring& value) -> HRESULT {
        return AppendCapabilityProperty(document, definition, property, type, value.c_str());
    };
    if (SUCCEEDED(hr)) hr = append(L"psf:DataType", L"xsd:QName", L"xsd:integer");
    if (SUCCEEDED(hr)) hr = append(L"psf:UnitType", L"xsd:string", unit);
    if (SUCCEEDED(hr)) hr = append(L"psf:Multiple", L"xsd:integer", L"1");
    if (SUCCEEDED(hr)) hr = append(L"psf:MinValue", L"xsd:integer", std::to_wstring(minimum));
    if (SUCCEEDED(hr)) hr = append(L"psf:MaxValue", L"xsd:integer", std::to_wstring(maximum));
    if (SUCCEEDED(hr)) hr = append(L"psf:DefaultValue", L"xsd:integer", std::to_wstring(defaultValue));
    if (SUCCEEDED(hr)) hr = append(L"psf:Mandatory", L"xsd:QName", L"psk:Optional");
    if (SUCCEEDED(hr)) hr = AppendChild(root, definition);
    if (definition) definition->Release();
    return hr;
}

void RemoveNamedSchemaElement(IXMLDOMDocument2* document, const wchar_t* tagName, const wchar_t* elementName) {
    if (!document || !tagName || !elementName) return;
    BSTR tag = SysAllocString(tagName);
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = tag ? document->getElementsByTagName(tag, &list) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    if (FAILED(hr) || !list) return;
    long count = 0;
    list->get_length(&count);
    for (long i = count - 1; i >= 0; --i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), elementName) == 0) {
                IXMLDOMNode* parent = nullptr;
                if (SUCCEEDED(element->get_parentNode(&parent)) && parent) {
                    IXMLDOMNode* removed = nullptr;
                    parent->removeChild(element, &removed);
                    if (removed) removed->Release();
                    parent->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
}

HRESULT EnsurePrivateSettingsCapability(IXMLDOMDocument2* capabilities) {
    if (!capabilities) return E_POINTER;
    IXMLDOMElement* root = nullptr;
    HRESULT hr = capabilities->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    std::wstring featureName, prefix;
    hr = BuildQualifiedName(capabilities, kPrivateNamespace, kPrivateFeatureLocalName, featureName);
    if (SUCCEEDED(hr)) hr = FindNamespacePrefix(capabilities, kPrivateNamespace, prefix);
    if (FAILED(hr)) {
        root->Release();
        return hr;
    }

    RemoveFeature(capabilities, featureName.c_str());
    const wchar_t* parameterSuffixes[] = {
        L"MediaWidthMm", L"MediaLengthMm", L"MarginMm",
        L"OffsetXmm", L"OffsetYmm", L"RotationDegrees",
        L"PlacementMode", L"MaterialProfile", L"MirrorWidth"
    };
    for (const auto* suffix : parameterSuffixes) {
        const std::wstring name = prefix + L":" + kPrivateParameterPrefix + suffix;
        RemoveNamedSchemaElement(capabilities, L"psf:ParameterDef", name.c_str());
    }

    auto addDefinition = [&](const wchar_t* local, const wchar_t* unit,
                             long long min, long long max, long long def) -> HRESULT {
        const std::wstring name = prefix + L":" + kPrivateParameterPrefix + local;
        return AppendIntegerParameterDefinition(capabilities, root, name.c_str(), unit, min, max, def);
    };
    hr = addDefinition(L"MediaWidthMm", L"mm", kMinWidthMm, kMaxWidthMm, kDefaultWidthMm);
    if (SUCCEEDED(hr)) hr = addDefinition(L"MediaLengthMm", L"mm", kMinLengthMm, kMaxLengthMm, kDefaultLengthMm);
    if (SUCCEEDED(hr)) hr = addDefinition(L"MarginMm", L"mm", 0, kMaxMarginMm, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"OffsetXmm", L"mm", -kMaxOffsetMm, kMaxOffsetMm, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"OffsetYmm", L"mm", -kMaxOffsetMm, kMaxOffsetMm, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"RotationDegrees", L"degrees", 0, 90, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"PlacementMode", L"enum", 0, 2, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"MaterialProfile", L"enum", 0, 4, 0);
    if (SUCCEEDED(hr)) hr = addDefinition(L"MirrorWidth", L"boolean", 0, 1, 0);

    IXMLDOMElement* feature = nullptr;
    IXMLDOMElement* option = nullptr;
    if (SUCCEEDED(hr))
        hr = CreateElement(capabilities, L"psf:Feature", L"name", featureName.c_str(), nullptr, &feature);
    if (SUCCEEDED(hr)) hr = AppendCapabilityProperty(capabilities, feature,
        L"psf:SelectionType", L"xsd:QName", L"psk:PickOne");
    if (SUCCEEDED(hr)) hr = AppendCapabilityProperty(capabilities, feature,
        L"psk:DisplayName", L"xsd:string", L"HC-630 Settings");
    const std::wstring optionName = prefix + L":Default";
    if (SUCCEEDED(hr))
        hr = CreateElement(capabilities, L"psf:Option", L"name", optionName.c_str(), nullptr, &option);
    // constrained is a PrintCapabilities Option attribute. A PrintTicket
    // Option intentionally omits it, but a capability Option must advertise
    // the availability state. Leaving it out makes the provider's capability
    // document incomplete and can cause PTMergeAndValidatePrintTicket to fail
    // even for a generic ticket with a null delta.
    if (SUCCEEDED(hr))
        hr = SetElementAttribute(capabilities, option, L"constrained", L"psk:None");
    if (SUCCEEDED(hr)) hr = AppendCapabilityProperty(capabilities, option,
        L"psk:DisplayName", L"xsd:string", L"Default");
    auto appendReference = [&](const wchar_t* propertyLocal, const wchar_t* parameterSuffix) -> HRESULT {
        const std::wstring propertyName = prefix + L":" + propertyLocal;
        const std::wstring parameterName = prefix + L":" + kPrivateParameterPrefix + parameterSuffix;
        return AppendPrivateParameterReference(capabilities, option,
            propertyName.c_str(), parameterName.c_str());
    };
    if (SUCCEEDED(hr)) hr = appendReference(L"MediaWidthMm", L"MediaWidthMm");
    if (SUCCEEDED(hr)) hr = appendReference(L"MediaLengthMm", L"MediaLengthMm");
    if (SUCCEEDED(hr)) hr = appendReference(L"MarginMm", L"MarginMm");
    if (SUCCEEDED(hr)) hr = appendReference(L"OffsetXmm", L"OffsetXmm");
    if (SUCCEEDED(hr)) hr = appendReference(L"OffsetYmm", L"OffsetYmm");
    if (SUCCEEDED(hr)) hr = appendReference(L"RotationDegrees", L"RotationDegrees");
    if (SUCCEEDED(hr)) hr = appendReference(L"PlacementMode", L"PlacementMode");
    if (SUCCEEDED(hr)) hr = appendReference(L"MaterialProfile", L"MaterialProfile");
    if (SUCCEEDED(hr)) hr = appendReference(L"MirrorWidth", L"MirrorWidth");
    if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
    if (SUCCEEDED(hr)) hr = AppendChild(root, feature);
    if (option) option->Release();
    if (feature) feature->Release();
    root->Release();
    return hr;
}

HRESULT RemoveParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName) {
    BSTR tag = SysAllocString(L"psf:ParameterInit");
    if (!tag) return E_OUTOFMEMORY;
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = document->getElementsByTagName(tag, &list);
    SysFreeString(tag);
    if (FAILED(hr) || !list) return FAILED(hr) ? hr : E_FAIL;
    long count = 0;
    list->get_length(&count);
    for (long i = count - 1; i >= 0; --i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), parameterName) == 0) {
                IXMLDOMNode* parent = nullptr;
                if (SUCCEEDED(element->get_parentNode(&parent)) && parent) {
                    IXMLDOMNode* removed = nullptr;
                    parent->removeChild(element, &removed);
                    if (removed) removed->Release();
                    parent->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
    return S_OK;
}

HRESULT AppendParameterInit(IXMLDOMDocument2* document, IXMLDOMNode* root,
                            const wchar_t* name, DWORD microns) {
    IXMLDOMElement* init = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ParameterInit", L"name", name, nullptr, &init);
    if (SUCCEEDED(hr)) {
        const std::wstring numeric = std::to_wstring(microns);
        IXMLDOMElement* value = nullptr;
        hr = CreateElement(document, L"psf:Value", L"xsi:type", L"xsd:integer", numeric.c_str(), &value);
        if (SUCCEEDED(hr)) hr = AppendChild(init, value);
        if (value) value->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(root, init);
    }
    if (init) init->Release();
    return hr;
}

HRESULT AppendParameterReference(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                                 const wchar_t* scoredName, const wchar_t* parameterName) {
    IXMLDOMElement* scored = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ScoredProperty", L"name", scoredName, nullptr, &scored);
    if (SUCCEEDED(hr)) {
        IXMLDOMElement* reference = nullptr;
        hr = CreateElement(document, L"psf:ParameterRef", L"name", parameterName, nullptr, &reference);
        if (SUCCEEDED(hr)) hr = AppendChild(scored, reference);
        if (reference) reference->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(parent, scored);
    }
    if (scored) scored->Release();
    return hr;
}

HRESULT SetPageMediaSizeTicket(IXMLDOMDocument2* document, const HOSACO_PRIVATE_DEVMODE& settings) {
    if (!document) return E_POINTER;
    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    std::wstring pageMediaSizeName;
    std::wstring widthParameterName;
    std::wstring heightParameterName;
    std::wstring mediaWidthName;
    std::wstring mediaHeightName;
    std::wstring customMediaSizeName;
    hr = BuildQualifiedName(document, kPskNamespace, L"PageMediaSize", pageMediaSizeName);
    if (SUCCEEDED(hr)) hr = BuildQualifiedName(document, kPskNamespace,
        L"PageMediaSizeMediaSizeWidth", widthParameterName);
    if (SUCCEEDED(hr)) hr = BuildQualifiedName(document, kPskNamespace,
        L"PageMediaSizeMediaSizeHeight", heightParameterName);
    if (SUCCEEDED(hr)) hr = BuildQualifiedName(document, kPskNamespace, L"MediaSizeWidth", mediaWidthName);
    if (SUCCEEDED(hr)) hr = BuildQualifiedName(document, kPskNamespace, L"MediaSizeHeight", mediaHeightName);
    if (SUCCEEDED(hr)) hr = BuildQualifiedName(document, kPskNamespace, L"CustomMediaSize", customMediaSizeName);
    if (FAILED(hr)) {
        root->Release();
        return hr;
    }

    RemoveFeature(document, pageMediaSizeName.c_str());
    hr = RemoveParameterInit(document, widthParameterName.c_str());
    if (SUCCEEDED(hr)) hr = RemoveParameterInit(document, heightParameterName.c_str());
    if (SUCCEEDED(hr)) hr = AppendParameterInit(document, root,
        widthParameterName.c_str(), settings.mediaWidthMm * 1000);
    if (SUCCEEDED(hr)) hr = AppendParameterInit(document, root,
        heightParameterName.c_str(), settings.mediaLengthMm * 1000);

    IXMLDOMElement* feature = nullptr;
    if (SUCCEEDED(hr)) hr = CreateElement(document, L"psf:Feature", L"name",
        pageMediaSizeName.c_str(), nullptr, &feature);
    if (SUCCEEDED(hr) && feature) {
        IXMLDOMElement* option = nullptr;
        hr = CreateElement(document, L"psf:Option", L"name",
            customMediaSizeName.c_str(), nullptr, &option);
        if (SUCCEEDED(hr) && option) {
            // Print Schema Feature/Option elements accept only the standard
            // name attribute. A custom "constrained" attribute makes the
            // queue default ticket fail PTMergeAndValidate.
            if (SUCCEEDED(hr)) hr = AppendParameterReference(document, option,
                mediaWidthName.c_str(), widthParameterName.c_str());
            if (SUCCEEDED(hr)) hr = AppendParameterReference(document, option,
                mediaHeightName.c_str(), heightParameterName.c_str());
            if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
        }
        if (option) option->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(root, feature);
    }
    if (feature) feature->Release();
    root->Release();
    return hr;
}

bool ReadParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName, DWORD& microns) {
    if (!document) return false;
    BSTR tag = SysAllocString(L"psf:ParameterInit");
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = tag ? document->getElementsByTagName(tag, &list) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    if (FAILED(hr) || !list) return false;
    long count = 0;
    list->get_length(&count);
    bool found = false;
    for (long i = 0; i < count && !found; ++i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), parameterName) == 0) {
                BSTR valueTag = SysAllocString(L"psf:Value");
                IXMLDOMNodeList* values = nullptr;
                if (valueTag) element->getElementsByTagName(valueTag, &values);
                if (valueTag) SysFreeString(valueTag);
                if (values) {
                    IXMLDOMNode* valueNode = nullptr;
                    if (SUCCEEDED(values->get_item(0, &valueNode)) && valueNode) {
                        const std::wstring text = ReadElementText(valueNode);
                        wchar_t* end = nullptr;
                        const unsigned long long parsed = _wcstoui64(text.c_str(), &end, 10);
                        if (end != text.c_str() && end && *end == L'\0' &&
                            parsed >= 30000 && parsed <= 4980000) {
                            microns = static_cast<DWORD>(parsed);
                            found = true;
                        }
                        valueNode->Release();
                    }
                    values->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
    return found;
}

bool ParseTicketMediaSize(IXMLDOMDocument2* document, DWORD& widthMm, DWORD& lengthMm) {
    std::wstring widthParameterName;
    std::wstring heightParameterName;
    if (FAILED(BuildQualifiedName(document, kPskNamespace,
            L"PageMediaSizeMediaSizeWidth", widthParameterName)) ||
        FAILED(BuildQualifiedName(document, kPskNamespace,
            L"PageMediaSizeMediaSizeHeight", heightParameterName)))
        return false;

    DWORD widthMicrons = 0, lengthMicrons = 0;
    if (!ReadParameterInit(document, widthParameterName.c_str(), widthMicrons) ||
        !ReadParameterInit(document, heightParameterName.c_str(), lengthMicrons))
        return false;
    widthMm = (widthMicrons + 500) / 1000;
    lengthMm = (lengthMicrons + 500) / 1000;
    return widthMm >= 30 && widthMm <= 630 && lengthMm >= 30 && lengthMm <= 4980;
}

bool ParseInteger(HWND dialog, int id, LONG& value, bool signedValue = false) {
    BOOL translated = FALSE;
    const UINT number = GetDlgItemInt(dialog, id, &translated, signedValue ? TRUE : FALSE);
    if (!translated) return false;
    value = signedValue ? static_cast<SHORT>(number) : static_cast<LONG>(number);
    return true;
}

void SetControlText(HWND dialog, int id, const wchar_t* text) {
    HWND control = GetDlgItem(dialog, id);
    if (control) SetWindowTextW(control, text);
}

void FillCombo(HWND dialog, int id, const wchar_t* const* values, int count, int selected);

void UpdateLanguage(HWND dialog, bool persian, HOSACO_PAGE_KIND kind) {
    ApplyRtl(dialog, persian);
    SetControlText(dialog, IDC_BRAND, persian
        ? L"HOSACO HC-630  |  \u062a\u0646\u0638\u06cc\u0645\u0627\u062a \u0686\u0627\u067e\u06af\u0631"
        : L"HOSACO HC-630  |  PRINT PROPERTIES");

    if (kind == HOSACO_PAGE_KIND::Paper) {
        SetControlText(dialog, IDC_MEDIA_HEADER, persian ? L"\u06a9\u0627\u063a\u0630 \u0648 \u06a9\u06cc\u0641\u06cc\u062a" : L"PAPER / QUALITY");
        SetControlText(dialog, IDC_PAPER_SIZE_LABEL, persian ? L"\u0627\u0646\u062f\u0627\u0632\u0647\u0654 \u06a9\u0627\u063a\u0630" : L"Paper Size");
        SetControlText(dialog, IDC_CUSTOM_SIZE, persian ? L"\u0627\u0646\u062f\u0627\u0632\u0647\u0654 \u0633\u0641\u0627\u0631\u0634\u06cc..." : L"Custom Size...");
        SetControlText(dialog, IDC_MEDIA_CURRENT_LABEL, persian ? L"\u0627\u0646\u062f\u0627\u0632\u0647\u0654 \u0641\u0639\u0644\u06cc \u0628\u0631\u0627\u06cc \u0627\u06cc\u0646 \u06a9\u0627\u0631" : L"Current job media");
        SetControlText(dialog, IDC_MATERIAL_LABEL, persian ? L"\u067e\u0631\u0648\u0641\u0627\u06cc\u0644 \u0645\u062a\u0631\u06cc\u0627\u0644" : L"Material profile");
        SetControlText(dialog, IDC_PREVIEW_TITLE, persian ? L"\u067e\u06cc\u0634\u200c\u0646\u0645\u0627\u06cc\u0634 \u0634\u0645\u0627\u062a\u06cc\u06a9 \u0645\u062f\u06cc\u0627" : L"SCHEMATIC MEDIA PREVIEW");
        SetControlText(dialog, IDC_PREVIEW_NOTE, persian
            ? L"\u0627\u0628\u0639\u0627\u062f \u0633\u0641\u0627\u0631\u0634\u06cc \u0641\u0642\u0637 \u0628\u0631\u0627\u06cc \u0647\u0645\u06cc\u0646 \u06a9\u0627\u0631 \u0686\u0627\u067e \u0627\u0639\u0645\u0627\u0644 \u0645\u06cc\u200c\u0634\u0648\u0646\u062f \u0648 \u0641\u0631\u0645 \u062f\u0627\u0626\u0645\u06cc Windows \u0627\u06cc\u062c\u0627\u062f \u0646\u0645\u06cc\u200c\u06a9\u0646\u0646\u062f."
            : L"Custom dimensions apply to this print job only. No permanent Windows Form is created.");
        const int paperSelected = static_cast<int>(SendDlgItemMessageW(dialog, IDC_PAPER_SIZE, CB_GETCURSEL, 0, 0));
        const int materialSelected = static_cast<int>(SendDlgItemMessageW(dialog, IDC_MATERIAL, CB_GETCURSEL, 0, 0));
        const wchar_t* paperOptions[] = { persian ? L"\u0631\u0648\u0644 \u0628\u0627 \u0627\u0646\u062f\u0627\u0632\u0647\u0654 \u062f\u0644\u062e\u0648\u0627\u0647 (CUSTOMSIZE)" : L"User-defined roll (CUSTOMSIZE)" };
        const wchar_t* materialOptions[] = {
            persian ? L"\u0639\u0645\u0648\u0645\u06cc" : L"General",
            persian ? L"\u0648\u06cc\u0646\u06cc\u0644" : L"Vinyl",
            persian ? L"\u06a9\u0627\u063a\u0630" : L"Paper",
            persian ? L"\u0627\u0646\u062a\u0642\u0627\u0644 \u062d\u0631\u0627\u0631\u062a\u06cc" : L"Heat transfer",
            persian ? L"\u0633\u0627\u06cc\u0631" : L"Other"
        };
        FillCombo(dialog, IDC_PAPER_SIZE, paperOptions, _countof(paperOptions), paperSelected < 0 ? 0 : paperSelected);
        FillCombo(dialog, IDC_MATERIAL, materialOptions, _countof(materialOptions), materialSelected < 0 ? 0 : materialSelected);
    } else if (kind == HOSACO_PAGE_KIND::Layout) {
        SetControlText(dialog, IDC_MEDIA_HEADER, persian ? L"\u0686\u06cc\u062f\u0645\u0627\u0646 \u0648 \u062c\u0627\u06cc\u06af\u0630\u0627\u0631\u06cc" : L"LAYOUT & PLACEMENT");
        SetControlText(dialog, IDC_ORIENTATION_LABEL, persian ? L"\u062c\u0647\u062a \u0635\u0641\u062d\u0647" : L"Orientation");
        SetControlText(dialog, IDC_ROTATION_LABEL, persian ? L"\u0686\u0631\u062e\u0634 \u0637\u0631\u062d" : L"Artwork rotation");
        SetControlText(dialog, IDC_PLACEMENT_LABEL, persian ? L"\u062c\u0627\u06cc\u06af\u0630\u0627\u0631\u06cc" : L"Placement");
        SetControlText(dialog, IDC_MIRROR, persian ? L"\u062e\u0631\u0648\u062c\u06cc \u0622\u06cc\u0646\u0647\u200c\u0627\u06cc" : L"Mirror output");
        SetControlText(dialog, IDC_MARGIN_LABEL, persian ? L"\u062d\u0627\u0634\u06cc\u0647\u0654 \u0627\u06cc\u0645\u0646\u06cc \u00b7 \u0645\u06cc\u0644\u06cc\u200c\u0645\u062a\u0631" : L"Safety margin \u00b7 mm");
        SetControlText(dialog, IDC_XOFFSET_LABEL, persian ? L"\u062c\u0627\u0628\u062c\u0627\u06cc\u06cc \u0627\u0641\u0642\u06cc X \u00b7 \u0645\u06cc\u0644\u06cc\u200c\u0645\u062a\u0631" : L"Offset X \u00b7 mm");
        SetControlText(dialog, IDC_YOFFSET_LABEL, persian ? L"\u062c\u0627\u0628\u062c\u0627\u06cc\u06cc \u0637\u0648\u0644\u06cc Y \u00b7 \u0645\u06cc\u0644\u06cc\u200c\u0645\u062a\u0631" : L"Offset Y \u00b7 mm");
        SetControlText(dialog, IDC_PREVIEW_TITLE, persian ? L"\u0645\u062d\u062f\u0648\u062f\u0647\u0654 \u0645\u062f\u06cc\u0627" : L"MEDIA BOUNDS");
        SetControlText(dialog, IDC_PREVIEW_NOTE, persian
            ? L"\u0627\u06cc\u0646 \u062a\u0635\u0648\u06cc\u0631 \u0634\u0645\u0627\u062a\u06cc\u06a9 \u0627\u0633\u062a\u061b \u067e\u06cc\u0634\u200c\u0646\u0645\u0627\u06cc\u0634 \u0637\u0631\u062d \u0648\u0627\u0642\u0639\u06cc \u062f\u0631 FreeHand \u06cc\u0627 HyCAD \u062f\u06cc\u062f\u0647 \u0645\u06cc\u200c\u0634\u0648\u062f."
            : L"Schematic only \u2014 actual artwork preview remains in FreeHand / HyCAD.");
        const int orientationSelected = static_cast<int>(SendDlgItemMessageW(dialog, IDC_ORIENTATION, CB_GETCURSEL, 0, 0));
        const int rotationSelected = static_cast<int>(SendDlgItemMessageW(dialog, IDC_ROTATION, CB_GETCURSEL, 0, 0));
        const int placementSelected = static_cast<int>(SendDlgItemMessageW(dialog, IDC_PLACEMENT, CB_GETCURSEL, 0, 0));
        const wchar_t* orientationOptions[] = { persian ? L"\u0639\u0645\u0648\u062f\u06cc" : L"Portrait", persian ? L"\u0627\u0641\u0642\u06cc" : L"Landscape" };
        const wchar_t* rotationOptions[] = {
            persian ? L"\u06f0 \u062f\u0631\u062c\u0647 \u00b7 \u0639\u0631\u0636 X / \u062a\u063a\u0630\u06cc\u0647 Y" : L"0\u00b0 \u00b7 Width X / Feed Y",
            persian ? L"\u06f9\u06f0 \u062f\u0631\u062c\u0647 \u0633\u0627\u0639\u062a\u200c\u06af\u0631\u062f" : L"90\u00b0 clockwise"
        };
        const wchar_t* placementOptions[] = {
            persian ? L"\u0644\u0628\u0647\u0654 \u0634\u0631\u0648\u0639 (\u0645\u0628\u062f\u0623 \u062a\u0648\u0642\u0641 \u0647\u062f)" : L"Start edge (head-stop origin)",
            persian ? L"\u0645\u0631\u06a9\u0632 \u0635\u0641\u062d\u0647" : L"Center on sheet",
            persian ? L"\u062a\u0646\u0627\u0633\u0628 \u0628\u0627 \u0635\u0641\u062d\u0647" : L"Fit to sheet"
        };
        FillCombo(dialog, IDC_ORIENTATION, orientationOptions, _countof(orientationOptions), orientationSelected < 0 ? 0 : orientationSelected);
        FillCombo(dialog, IDC_ROTATION, rotationOptions, _countof(rotationOptions), rotationSelected < 0 ? 0 : rotationSelected);
        FillCombo(dialog, IDC_PLACEMENT, placementOptions, _countof(placementOptions), placementSelected < 0 ? 0 : placementSelected);
    } else {
        SetControlText(dialog, IDC_TOOL_HEADER, persian ? L"\u062a\u0646\u0638\u06cc\u0645\u0627\u062a \u067e\u06cc\u0634\u0631\u0641\u062a\u0647" : L"ADVANCED SETTINGS");
        SetControlText(dialog, IDC_COPIES_LABEL, persian ? L"\u062a\u0639\u062f\u0627\u062f \u0646\u0633\u062e\u0647" : L"Copies");
        SetControlText(dialog, IDC_SPEED_LABEL, persian ? L"\u0633\u0631\u0639\u062a \u0628\u0631\u0634" : L"Cutting speed");
        SetControlText(dialog, IDC_FORCE_LABEL, persian ? L"\u0641\u0634\u0627\u0631 / \u0646\u06cc\u0631\u0648\u06cc \u0627\u0628\u0632\u0627\u0631" : L"Tool pressure / force");
        SetControlText(dialog, IDC_PROTOCOL_NOTE, persian
            ? L"\u0641\u0631\u0645\u0627\u0646 \u062f\u0633\u062a\u06af\u0627\u0647\u060c \u0648\u0627\u062d\u062f\u0647\u0627 \u0648 \u0645\u062d\u062f\u0648\u062f\u0647\u0654 \u0627\u06cc\u0645\u0646 \u0647\u0646\u0648\u0632 \u062a\u0623\u06cc\u06cc\u062f \u0646\u0634\u062f\u0647\u200c\u0627\u0646\u062f\u061b \u06a9\u0646\u062a\u0631\u0644 \u0633\u0631\u0639\u062a \u0648 \u0641\u0634\u0627\u0631 \u0642\u0641\u0644 \u0645\u06cc\u200c\u0645\u0627\u0646\u062f."
            : L"Controller command, units and safe operating range are not verified; speed and pressure stay locked.");
    }
    SetControlText(dialog, IDC_LANGUAGE, persian ? L"EN" : L"FA");
}

void LayoutCustomMediaDialog(HWND dialog);

void UpdateCustomSizeLanguage(HWND dialog, bool persian) {
    ApplyRtl(dialog, persian);
    SetWindowTextW(dialog, persian ? L"\u0627\u0646\u062f\u0627\u0632\u0647\u0654 \u0633\u0641\u0627\u0631\u0634\u06cc \u0645\u062f\u06cc\u0627" : L"Custom Media Size");
    SetControlText(dialog, IDC_CUSTOM_PRESET_LABEL, persian ? L"\u067e\u0631\u0648\u0641\u0627\u06cc\u0644\u200c\u0647\u0627\u06cc \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647\u0654 \u06a9\u0627\u063a\u0630" : L"Saved paper presets");
    SetControlText(dialog, IDC_CUSTOM_PRESET_NAME_LABEL, persian ? L"\u0646\u0627\u0645 \u067e\u0631\u0648\u0641\u0627\u06cc\u0644" : L"Preset name");
    SetControlText(dialog, IDC_CUSTOM_SAVE_PRESET, persian ? L"\u0630\u062e\u06cc\u0631\u0647" : L"Save preset");
    SetControlText(dialog, IDC_CUSTOM_DELETE_PRESET, persian ? L"\u062d\u0630\u0641" : L"Delete");
    SetControlText(dialog, IDC_CUSTOM_WIDTH_GROUP, persian ? L"X · عرض رسانه" : L"X · MEDIA WIDTH");
    SetControlText(dialog, IDC_CUSTOM_LENGTH_GROUP, persian ? L"Y · طول تغذیه" : L"Y · FEED LENGTH");
    SetControlText(dialog, IDC_CUSTOM_WIDTH_LABEL, persian ? L"\u0639\u0631\u0636 \u0645\u062f\u06cc\u0627 (X \u00b7 \u0639\u0631\u0636\u06cc)" : L"Media Width (X — across media)");
    SetControlText(dialog, IDC_CUSTOM_LENGTH_LABEL, persian ? L"\u0637\u0648\u0644 \u062a\u063a\u0630\u06cc\u0647 (Y \u00b7 \u062c\u0647\u062a \u062a\u063a\u0630\u06cc\u0647)" : L"Feed Length (Y — feed direction)");
    SetControlText(dialog, IDC_CUSTOM_UNITS_LABEL, persian ? L"\u0648\u0627\u062d\u062f \u0627\u0646\u062f\u0627\u0632\u0647\u200c\u06af\u06cc\u0631\u06cc" : L"Units");
    SetControlText(dialog, IDC_CUSTOM_STATUS, L"");
    SetControlText(dialog, IDC_CUSTOM_RANGE, persian
        ? L"\u0645\u062d\u062f\u0648\u062f\u0647\u0654 \u0646\u0631\u0645\u200c\u0627\u0641\u0632\u0627\u0631\u06cc: \u0639\u0631\u0636 \u06f3\u06f0 \u062a\u0627 \u06f6\u06f3\u06f0\u061b \u0637\u0648\u0644 \u062a\u063a\u0630\u06cc\u0647 \u06f3\u06f0 \u062a\u0627 \u06f4\u06f9\u06f8\u06f0 \u0645\u06cc\u0644\u06cc\u200c\u0645\u062a\u0631"
        : L"Software range: Width 30\u2013630 mm; Feed length 30\u20134980 mm");
    SetControlText(dialog, IDC_CUSTOM_JOB_ONLY, persian
        ? L"\u0641\u0642\u0637 \u0628\u0631\u0627\u06cc \u0647\u0645\u06cc\u0646 \u06a9\u0627\u0631 \u0686\u0627\u067e \u00b7 \u0628\u062f\u0648\u0646 \u0646\u06cc\u0627\u0632 \u0628\u0647 \u0645\u062f\u06cc\u0631 \u00b7 \u0628\u062f\u0648\u0646 \u0641\u0631\u0645 \u062f\u0627\u0626\u0645\u06cc Windows"
        : L"Apply to this print job only \u00b7 No admin rights \u00b7 No permanent Windows Form");
    SetControlText(dialog, IDC_CUSTOM_LANGUAGE, persian ? L"EN" : L"FA");
    SetControlText(dialog, IDC_CUSTOM_APPLY, persian ? L"\u0627\u0639\u0645\u0627\u0644" : L"Apply");
    SetControlText(dialog, IDC_CUSTOM_OK, persian ? L"\u062a\u0623\u06cc\u06cc\u062f" : L"OK");
    SetControlText(dialog, IDC_CUSTOM_CANCEL, persian ? L"\u0644\u063a\u0648" : L"Cancel");
    const int selectedUnit = static_cast<int>(SendDlgItemMessageW(dialog, IDC_CUSTOM_UNITS, CB_GETCURSEL, 0, 0));
    const wchar_t* unitOptions[] = {
        persian ? L"\u0645\u06cc\u0644\u06cc\u200c\u0645\u062a\u0631 (mm)" : L"Millimeters (mm)",
        persian ? L"\u0627\u06cc\u0646\u0686 (in)" : L"Inches (in)"
    };
    FillCombo(dialog, IDC_CUSTOM_UNITS, unitOptions, _countof(unitOptions), selectedUnit < 0 ? 0 : selectedUnit);
    LayoutCustomMediaDialog(dialog);
}

void FillCombo(HWND dialog, int id, const wchar_t* const* values, int count, int selected) {
    HWND combo = GetDlgItem(dialog, id);
    if (!combo) return;
    SendMessageW(combo, CB_RESETCONTENT, 0, 0);
    for (int i = 0; i < count; ++i) SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(values[i]));
    SendMessageW(combo, CB_SETCURSEL, selected, 0);
}

void DrawPreview(const DRAWITEMSTRUCT* item, HWND dialog, const PAGE_CONTEXT* context) {
    if (!item || !item->hDC || !context) return;
    HDC dc = item->hDC;
    RECT r = item->rcItem;
    FillRect(dc, &r, g_whiteBrush ? g_whiteBrush : GetSysColorBrush(COLOR_WINDOW));
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(39, 55, 73));
    LONG width = static_cast<LONG>(context->settings ? context->settings->mediaWidthMm : context->pendingWidthMm);
    LONG length = static_cast<LONG>(context->settings ? context->settings->mediaLengthMm : context->pendingLengthMm);
    LONG margin = 0, xOffset = 0, yOffset = 0;
    if (context->kind == HOSACO_PAGE_KIND::Layout) {
        margin = GetDlgItemInt(dialog, IDC_MARGIN, nullptr, FALSE);
        xOffset = static_cast<SHORT>(GetDlgItemInt(dialog, IDC_XOFFSET, nullptr, TRUE));
        yOffset = static_cast<SHORT>(GetDlgItemInt(dialog, IDC_YOFFSET, nullptr, TRUE));
    }
    if (width < 30 || width > 630) width = 630;
    if (length < 30 || length > 4980) length = 1000;
    if (margin < 0 || margin > 100) margin = 0;

    RECT canvas = r;
    InflateRect(&canvas, -12, -12);
    const double ratio = static_cast<double>(width) / static_cast<double>(length);
    int paperHeight = (std::max)(60, static_cast<int>(canvas.bottom - canvas.top - 34));
    int paperWidth = static_cast<int>(paperHeight * ratio);
    const int maxWidth = (std::max)(80, static_cast<int>(canvas.right - canvas.left - 28));
    if (paperWidth > maxWidth) {
        paperWidth = maxWidth;
        paperHeight = static_cast<int>(paperWidth / ratio);
    }
    RECT paper{canvas.left + (canvas.right - canvas.left - paperWidth) / 2,
               canvas.top + 6,
               canvas.left + (canvas.right - canvas.left - paperWidth) / 2 + paperWidth,
               canvas.top + 6 + paperHeight};
    HBRUSH paperBrush = CreateSolidBrush(RGB(250, 252, 255));
    HPEN edgePen = CreatePen(PS_SOLID, 1, RGB(85, 135, 184));
    HGDIOBJ oldBrush = SelectObject(dc, paperBrush);
    HGDIOBJ oldPen = SelectObject(dc, edgePen);
    Rectangle(dc, paper.left, paper.top, paper.right, paper.bottom);
    const double sx = paperWidth / static_cast<double>(width);
    const double sy = paperHeight / static_cast<double>(length);
    RECT safe{paper.left + static_cast<int>(margin * sx),
              paper.top + static_cast<int>(margin * sy),
              paper.right - static_cast<int>(margin * sx),
              paper.bottom - static_cast<int>(margin * sy)};
    HPEN safePen = CreatePen(PS_DASH, 1, RGB(56, 151, 113));
    SelectObject(dc, GetStockObject(HOLLOW_BRUSH));
    SelectObject(dc, safePen);
    Rectangle(dc, safe.left, safe.top, safe.right, safe.bottom);
    const int originX = (std::clamp)(safe.left + static_cast<int>(xOffset * sx), paper.left, paper.right);
    const int originY = (std::clamp)(safe.top + static_cast<int>(yOffset * sy), paper.top, paper.bottom);
    HPEN originPen = CreatePen(PS_SOLID, 2, RGB(226, 105, 83));
    SelectObject(dc, originPen);
    MoveToEx(dc, originX - 6, originY, nullptr); LineTo(dc, originX + 7, originY);
    MoveToEx(dc, originX, originY - 6, nullptr); LineTo(dc, originX, originY + 7);
    SetTextColor(dc, RGB(35, 105, 167));
    wchar_t dimension[80]{};
    StringCchPrintfW(dimension, _countof(dimension), L"%ld \u00d7 %ld mm", width, length);
    DrawTextW(dc, dimension, -1, &canvas, DT_CENTER | DT_BOTTOM | DT_SINGLELINE);
    SelectObject(dc, oldPen);
    SelectObject(dc, oldBrush);
    DeleteObject(originPen);
    DeleteObject(safePen);
    DeleteObject(edgePen);
    DeleteObject(paperBrush);
}

bool ReadSettingsFromDialog(HWND dialog, HOSACO_PRIVATE_DEVMODE& s, PAGE_CONTEXT* context) {
    if (!context) return false;
    if (context->kind == HOSACO_PAGE_KIND::Paper) {
        const LRESULT material = SendDlgItemMessageW(dialog, IDC_MATERIAL, CB_GETCURSEL, 0, 0);
        if (material < 0) return false;
        s.mediaWidthMm = context->pendingWidthMm;
        s.mediaLengthMm = context->pendingLengthMm;
        s.materialProfile = static_cast<DWORD>(material);
    } else if (context->kind == HOSACO_PAGE_KIND::Layout) {
        LONG margin = 0, offsetX = 0, offsetY = 0;
        if (!ParseInteger(dialog, IDC_MARGIN, margin) ||
            !ParseInteger(dialog, IDC_XOFFSET, offsetX, true) ||
            !ParseInteger(dialog, IDC_YOFFSET, offsetY, true))
            return false;
        const LRESULT rotation = SendDlgItemMessageW(dialog, IDC_ROTATION, CB_GETCURSEL, 0, 0);
        const LRESULT placement = SendDlgItemMessageW(dialog, IDC_PLACEMENT, CB_GETCURSEL, 0, 0);
        const LRESULT orientation = SendDlgItemMessageW(dialog, IDC_ORIENTATION, CB_GETCURSEL, 0, 0);
        if (rotation < 0 || placement < 0 || placement > 2 || orientation < 0 || orientation > 1)
            return false;
        s.marginMm = static_cast<DWORD>(margin);
        s.offsetXmm = offsetX;
        s.offsetYmm = offsetY;
        s.rotationDegrees = rotation == 1 ? 90u : 0u;
        s.placementMode = static_cast<DWORD>(placement);
        s.mirrorWidth = IsDlgButtonChecked(dialog, IDC_MIRROR) == BST_CHECKED ? 1u : 0u;
        context->pendingOrientation = orientation == 1 ? DMORIENT_LANDSCAPE : DMORIENT_PORTRAIT;
    }
    s.header.dwSize = sizeof(s);
    s.header.dwSignature = kSignature;
    s.header.dwVersion = kVersion;
    return ValidateSettings(s);
}

bool ReadCustomDimension(HWND dialog, int id, bool inches, double& millimeters) {
    wchar_t buffer[64]{};
    GetDlgItemTextW(dialog, id, buffer, _countof(buffer));
    wchar_t* end = nullptr;
    const double value = wcstod(buffer, &end);
    if (end == buffer || !end || *end != L'\0' || !std::isfinite(value) || value <= 0.0)
        return false;
    millimeters = inches ? value * 25.4 : value;
    return std::isfinite(millimeters);
}

void WriteCustomDimension(HWND dialog, int id, DWORD millimeters, bool inches) {
    wchar_t buffer[64]{};
    if (inches) {
        StringCchPrintfW(buffer, _countof(buffer), L"%.2f", millimeters / 25.4);
    } else {
        StringCchPrintfW(buffer, _countof(buffer), L"%lu", static_cast<unsigned long>(millimeters));
    }
    SetDlgItemTextW(dialog, id, buffer);
}

void SetCustomPresetStatus(HWND dialog, const std::wstring& status) {
    SetControlText(dialog, IDC_CUSTOM_STATUS, status.c_str());
}

void RefreshCustomPresetCombo(HWND dialog, CUSTOM_SIZE_CONTEXT* context, const std::wstring& selectedName = {}) {
    if (!context) return;
    HWND combo = GetDlgItem(dialog, IDC_CUSTOM_PRESETS);
    if (!combo) return;
    SendMessageW(combo, CB_RESETCONTENT, 0, 0);
    int selected = -1;
    for (size_t i = 0; i < context->presets.size(); ++i) {
        const auto& preset = context->presets[i];
        SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(preset.name.c_str()));
        if (!selectedName.empty() && _wcsicmp(preset.name.c_str(), selectedName.c_str()) == 0)
            selected = static_cast<int>(i);
    }
    SendMessageW(combo, CB_SETCURSEL, selected, 0);
}

bool ReadCustomDimensionsMm(HWND dialog, CUSTOM_SIZE_CONTEXT* context, DWORD& widthMm, DWORD& lengthMm) {
    if (!context) return false;
    double width = 0.0, length = 0.0;
    if (!ReadCustomDimension(dialog, IDC_CUSTOM_WIDTH, context->inches, width) ||
        !ReadCustomDimension(dialog, IDC_CUSTOM_LENGTH, context->inches, length))
        return false;
    const long roundedWidth = static_cast<long>(std::llround(width));
    const long roundedLength = static_cast<long>(std::llround(length));
    if (roundedWidth < kMinWidthMm || roundedWidth > kMaxWidthMm ||
        roundedLength < kMinLengthMm || roundedLength > kMaxLengthMm)
        return false;
    widthMm = static_cast<DWORD>(roundedWidth);
    lengthMm = static_cast<DWORD>(roundedLength);
    return true;
}

void SaveCustomMediaPreset(HWND dialog, CUSTOM_SIZE_CONTEXT* context) {
    if (!context) return;
    wchar_t nameBuffer[128]{};
    GetDlgItemTextW(dialog, IDC_CUSTOM_PRESET_NAME, nameBuffer, _countof(nameBuffer));
    std::wstring name(nameBuffer);
    while (!name.empty() && std::iswspace(name.front())) name.erase(name.begin());
    while (!name.empty() && std::iswspace(name.back())) name.pop_back();
    DWORD widthMm = 0, lengthMm = 0;
    if (!IsValidMediaPresetName(name)) {
        SetCustomPresetStatus(dialog, context->page && context->page->persian
            ? L"نام باید 1 تا 48 کاراکت بدون نشانه‌های ممنوع باشد."
            : L"Enter a name of 1–48 characters; file-system symbols are not allowed.");
        return;
    }
    if (!ReadCustomDimensionsMm(dialog, context, widthMm, lengthMm)) {
        SetCustomPresetStatus(dialog, context->page && context->page->persian
            ? L"ابعاد معتبر وارد کنید: عرض 30–630 و طول تغذیه 30–4980 میلی‌متر."
            : L"Enter valid dimensions: width 30–630 mm and feed length 30–4980 mm.");
        return;
    }
    if (!SaveMediaPresetToRegistry(name, widthMm, lengthMm)) {
        SetCustomPresetStatus(dialog, context->page && context->page->persian
            ? L"ذخیره ناموفق بود. حداکثر 32 پروفایل مجاز است."
            : L"Could not save. A maximum of 32 presets is allowed.");
        return;
    }
    auto found = std::find_if(context->presets.begin(), context->presets.end(),
        [&](const MEDIA_PRESET& preset) { return _wcsicmp(preset.name.c_str(), name.c_str()) == 0; });
    if (found == context->presets.end()) context->presets.push_back({name, widthMm, lengthMm});
    else { found->name = name; found->widthMm = widthMm; found->lengthMm = lengthMm; }
    std::sort(context->presets.begin(), context->presets.end(),
        [](const MEDIA_PRESET& a, const MEDIA_PRESET& b) { return _wcsicmp(a.name.c_str(), b.name.c_str()) < 0; });
    RefreshCustomPresetCombo(dialog, context, name);
    SetCustomPresetStatus(dialog, context->page && context->page->persian
        ? L"پروفایل کاغذ ذخیره شد."
        : L"Paper preset saved for reuse.");
}

void DeleteCustomMediaPreset(HWND dialog, CUSTOM_SIZE_CONTEXT* context) {
    if (!context) return;
    const LRESULT selected = SendDlgItemMessageW(dialog, IDC_CUSTOM_PRESETS, CB_GETCURSEL, 0, 0);
    if (selected < 0 || static_cast<size_t>(selected) >= context->presets.size()) {
        SetCustomPresetStatus(dialog, context->page && context->page->persian
            ? L"ابتدا یک پروفایل را انتخاب کنید."
            : L"Select a saved preset to delete.");
        return;
    }
    const auto name = context->presets[static_cast<size_t>(selected)].name;
    const int answer = MessageBoxW(dialog,
        context->page && context->page->persian
            ? L"این پروفایل ذخیره‌شده حذف شود؟"
            : L"Delete this saved paper preset?",
        L"HOSACO HC-630", MB_YESNO | MB_ICONQUESTION);
    if (answer != IDYES) return;
    if (!DeleteMediaPresetFromRegistry(name)) {
        SetCustomPresetStatus(dialog, context->page && context->page->persian
            ? L"حذف پروفایل ناموفق بود."
            : L"Could not delete the selected preset.");
        return;
    }
    context->presets.erase(context->presets.begin() + selected);
    RefreshCustomPresetCombo(dialog, context);
    SetCustomPresetStatus(dialog, context->page && context->page->persian
        ? L"پروفایل حذف شد."
        : L"Preset deleted.");
}

void LayoutCustomMediaDialog(HWND dialog) {
    RECT client{};
    if (!GetClientRect(dialog, &client)) return;
    const int width = client.right - client.left;
    const int height = client.bottom - client.top;
    if (width < 320 || height < 420) return;

    const int margin = 18;
    const int rowWidth = width - margin * 2;
    const int columnGap = 16;
    const int columnWidth = (std::max)(110, (rowWidth - columnGap) / 2);
    auto place = [&](int id, int x, int y, int w, int h) {
        HWND control = GetDlgItem(dialog, id);
        if (control) SetWindowPos(control, nullptr, x, y, (std::max)(1, w), (std::max)(1, h),
            SWP_NOZORDER | SWP_NOACTIVATE);
    };

    place(IDC_CUSTOM_LANGUAGE, width - margin - 82, 8, 82, 28);
    place(IDC_CUSTOM_PRESET_LABEL, margin, 40, rowWidth, 20);
    place(IDC_CUSTOM_PRESETS, margin, 61, rowWidth, 28);
    place(IDC_CUSTOM_PRESET_NAME_LABEL, margin, 98, rowWidth, 20);
    const int deleteWidth = 82, saveWidth = 92, buttonGap = 8;
    const int nameWidth = (std::max)(130, rowWidth - deleteWidth - saveWidth - buttonGap * 2);
    place(IDC_CUSTOM_PRESET_NAME, margin, 120, nameWidth, 28);
    place(IDC_CUSTOM_SAVE_PRESET, margin + nameWidth + buttonGap, 120, saveWidth, 30);
    place(IDC_CUSTOM_DELETE_PRESET, margin + nameWidth + buttonGap + saveWidth + buttonGap,
        120, deleteWidth, 30);

    // Keep X and Y as two separate, equally prominent controls. They share a row
    // so the across-media axis cannot be mistaken for the feed direction.
    const int rightColumn = margin + columnWidth + columnGap;
    place(IDC_CUSTOM_WIDTH_GROUP, margin, 154, columnWidth, 104);
    place(IDC_CUSTOM_LENGTH_GROUP, rightColumn, 154, columnWidth, 104);
    place(IDC_CUSTOM_WIDTH_LABEL, margin + 12, 174, columnWidth - 24, 20);
    place(IDC_CUSTOM_WIDTH, margin + 12, 198, columnWidth - 24, 30);
    place(IDC_CUSTOM_LENGTH_LABEL, rightColumn + 12, 174, columnWidth - 24, 20);
    place(IDC_CUSTOM_LENGTH, rightColumn + 12, 198, columnWidth - 24, 30);

    place(IDC_CUSTOM_UNITS_LABEL, margin, 270, rowWidth, 20);
    place(IDC_CUSTOM_UNITS, margin, 291, (std::min)(260, rowWidth), 30);
    place(IDC_CUSTOM_RANGE, margin, 330, rowWidth, 38);
    place(IDC_CUSTOM_JOB_ONLY, margin, 371, rowWidth, 46);

    const int buttonWidth = 84, buttonHeight = 30, gap = 8, bottom = 12;
    const int buttonY = (std::max)(height - buttonHeight - bottom, 470);
    place(IDC_CUSTOM_STATUS, margin, buttonY - 40, rowWidth, 32);
    place(IDC_CUSTOM_OK, width - margin - buttonWidth, buttonY, buttonWidth, buttonHeight);
    place(IDC_CUSTOM_APPLY, width - margin - (buttonWidth + gap) * 2 + gap, buttonY, buttonWidth, buttonHeight);
    place(IDC_CUSTOM_CANCEL, width - margin - (buttonWidth + gap) * 3 + gap, buttonY, buttonWidth, buttonHeight);
}

constexpr int kPropertySheetApplyButtonId = 0x3021; // ID_APPLY_NOW from prsht.h

struct PROPERTY_SHEET_SEARCH {
    HWND propertyPage = nullptr;
    HWND propertySheet = nullptr;
    HWND applyFallback = nullptr;
    DWORD threadId = 0;
    DWORD processId = 0;
    unsigned topLevelWindowsScanned = 0;
    unsigned childWindowsScanned = 0;
};

bool InspectPropertySheetCandidate(HWND candidate, PROPERTY_SHEET_SEARCH* search) {
    if (!candidate || !IsWindow(candidate) || !search) return true;
    DWORD processId = 0;
    GetWindowThreadProcessId(candidate, &processId);
    if (processId != search->processId) return true;

    ++search->childWindowsScanned;
    const HWND currentPage = PropSheet_GetCurrentPageHwnd(candidate);
    if (currentPage == search->propertyPage) {
        search->propertySheet = candidate;
        return false;
    }
    if (!search->applyFallback &&
        GetDlgItem(candidate, kPropertySheetApplyButtonId))
        search->applyFallback = candidate;
    return true;
}

BOOL CALLBACK InspectPropertySheetChild(HWND candidate, LPARAM parameter) {
    auto* search = reinterpret_cast<PROPERTY_SHEET_SEARCH*>(parameter);
    return InspectPropertySheetCandidate(candidate, search) ? TRUE : FALSE;
}

BOOL CALLBACK InspectPropertySheetTopLevel(HWND candidate, LPARAM parameter) {
    auto* search = reinterpret_cast<PROPERTY_SHEET_SEARCH*>(parameter);
    if (!search || !candidate || !IsWindow(candidate)) return TRUE;
    DWORD processId = 0;
    GetWindowThreadProcessId(candidate, &processId);
    if (processId != search->processId) return TRUE;

    ++search->topLevelWindowsScanned;
    if (!InspectPropertySheetCandidate(candidate, search)) return FALSE;
    if (search->propertySheet) return FALSE;

    // CPSUI/PrintUI can host the actual sheet below another process-owned
    // top-level window. Scan all descendants as a fallback, not only HWND
    // ancestors of the OEM page.
    EnumChildWindows(candidate, InspectPropertySheetChild, parameter);
    return search->propertySheet == nullptr;
}

HWND FindOwningPropertySheet(HWND propertyPage, PROPERTY_SHEET_SEARCH* diagnostics = nullptr) {
    if (!propertyPage || !IsWindow(propertyPage)) return nullptr;

    PROPERTY_SHEET_SEARCH search{};
    search.propertyPage = propertyPage;
    search.threadId = GetWindowThreadProcessId(propertyPage, &search.processId);

    // First search the page's UI thread (the normal PropertySheet case).
    if (search.threadId)
        EnumThreadWindows(search.threadId, InspectPropertySheetTopLevel,
            reinterpret_cast<LPARAM>(&search));

    // If PrintUI/CPSUI hosted the page on a separate UI thread or nested it
    // under another dialog, search all top-level windows and descendants in
    // the process that owns the page HWND.
    if (!search.propertySheet && search.processId)
        EnumWindows(InspectPropertySheetTopLevel, reinterpret_cast<LPARAM>(&search));

    if (diagnostics) *diagnostics = search;
    return search.propertySheet ? search.propertySheet : search.applyFallback;
}

void MarkPropertyPageChanged(HWND propertyPage) {
    if (!propertyPage || !IsWindow(propertyPage)) return;

    PROPERTY_SHEET_SEARCH search{};
    HWND propertySheet = FindOwningPropertySheet(propertyPage, &search);
    if (!propertySheet) {
        wchar_t trace[256]{};
        StringCchPrintfW(trace, _countof(trace),
            L"PSM_CHANGED not sent: no CPSUI sheet found (PID=%lu thread=%lu top-level HWNDs=%u child HWNDs=%u page=0x%p).",
            static_cast<unsigned long>(search.processId), static_cast<unsigned long>(search.threadId),
            search.topLevelWindowsScanned, search.childWindowsScanned, propertyPage);
        TraceOemUi(trace);
        return;
    }

    HWND applyButton = GetDlgItem(propertySheet, kPropertySheetApplyButtonId);
    const bool enabledBefore = applyButton && IsWindowEnabled(applyButton);
    PropSheet_Changed(propertySheet, propertyPage);
    const bool enabledAfter = applyButton && IsWindowEnabled(applyButton);

    wchar_t trace[256]{};
    StringCchPrintfW(trace, _countof(trace),
        L"Property page marked changed (PSM_CHANGED): sheet=0x%p page=0x%p; source=thread-window enumeration; Apply enabled %u -> %u; await PSN_APPLY.",
        propertySheet, propertyPage, enabledBefore ? 1u : 0u, enabledAfter ? 1u : 0u);
    TraceOemUi(trace);
}

bool CommitCustomDialog(HWND dialog, CUSTOM_SIZE_CONTEXT* context) {
    if (!context || !context->page) return false;
    DWORD widthMm = 0, lengthMm = 0;
    if (!ReadCustomDimensionsMm(dialog, context, widthMm, lengthMm)) return false;

    // Keep the edit in the page's pending state until Windows sends PSN_APPLY.
    // Writing DEVMODE here bypassed the property-sheet dirty/apply contract,
    // allowing the dialog to show the new size while the print job kept its
    // previous 630 x 1000 mm media.
    context->page->pendingWidthMm = widthMm;
    context->page->pendingLengthMm = lengthMm;
    HWND propertyPage = GetParent(dialog);
    SetMediaSummary(propertyPage, context->page);
    HWND preview = GetDlgItem(propertyPage, IDC_PREVIEW);
    if (preview) InvalidateRect(preview, nullptr, TRUE);
    // The parent page is disabled while this modal editor is open. It is
    // marked changed by HOSACOPageProc after DialogBoxParamW returns.
    return true;
}

INT_PTR CALLBACK CustomMediaSizeProc(HWND dialog, UINT message, WPARAM wParam, LPARAM lParam) {
    auto* context = reinterpret_cast<CUSTOM_SIZE_CONTEXT*>(GetWindowLongPtrW(dialog, GWLP_USERDATA));
    switch (message) {
    case WM_INITDIALOG: {
        TraceOemUi(L"CustomMediaSize: WM_INITDIALOG entered");
        context = reinterpret_cast<CUSTOM_SIZE_CONTEXT*>(lParam);
        SetWindowLongPtrW(dialog, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(context));
        if (!context || !context->page) return FALSE;
        // DS_MODALFRAME creates a fixed modal border on some Windows builds.
        // Reconfigure the actual HWND as a thick-frame resizable dialog.
        LONG_PTR windowStyle = GetWindowLongPtrW(dialog, GWL_STYLE);
        windowStyle &= ~static_cast<LONG_PTR>(DS_MODALFRAME);
        windowStyle |= WS_THICKFRAME | WS_MAXIMIZEBOX | WS_SYSMENU;
        SetWindowLongPtrW(dialog, GWL_STYLE, windowStyle);
        SetWindowPos(dialog, nullptr, 0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
        const wchar_t* units[] = {L"Millimeters (mm)", L"Inches (in)"};
        FillCombo(dialog, IDC_CUSTOM_UNITS, units, _countof(units), 0);
        WriteCustomDimension(dialog, IDC_CUSTOM_WIDTH, context->page->pendingWidthMm, false);
        WriteCustomDimension(dialog, IDC_CUSTOM_LENGTH, context->page->pendingLengthMm, false);
        const bool presetsLoaded = LoadMediaPresetsFromRegistry(context->presets);
        RefreshCustomPresetCombo(dialog, context);
        UpdateCustomSizeLanguage(dialog, context->page->persian);
        if (!presetsLoaded)
            SetCustomPresetStatus(dialog, context->page->persian
                ? L"\u062e\u0648\u0627\u0646\u062f\u0646 \u067e\u0631\u0648\u0641\u0627\u06cc\u0644\u200c\u0647\u0627 \u0627\u0645\u06a9\u0627\u0646\u200c\u067e\u0630\u06cc\u0631 \u0646\u06cc\u0633\u062a."
                : L"Saved presets could not be read from this Windows user profile.");
        LayoutCustomMediaDialog(dialog);
        return TRUE;
    }
    case WM_GETMINMAXINFO: {
        auto* limits = reinterpret_cast<MINMAXINFO*>(lParam);
        if (limits) {
            limits->ptMinTrackSize.x = 570;
            limits->ptMinTrackSize.y = 620;
        }
        return TRUE;
    }
    case WM_SIZE:
        LayoutCustomMediaDialog(dialog);
        return TRUE;
    case WM_COMMAND:
        if (LOWORD(wParam) == IDC_CUSTOM_LANGUAGE && HIWORD(wParam) == BN_CLICKED && context && context->page) {
            context->page->persian = !context->page->persian;
            UpdateCustomSizeLanguage(dialog, context->page->persian);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_PRESETS && HIWORD(wParam) == CBN_SELCHANGE && context) {
            const LRESULT selected = SendDlgItemMessageW(dialog, IDC_CUSTOM_PRESETS, CB_GETCURSEL, 0, 0);
            if (selected >= 0 && static_cast<size_t>(selected) < context->presets.size()) {
                const auto& preset = context->presets[static_cast<size_t>(selected)];
                WriteCustomDimension(dialog, IDC_CUSTOM_WIDTH, preset.widthMm, context->inches);
                WriteCustomDimension(dialog, IDC_CUSTOM_LENGTH, preset.lengthMm, context->inches);
                SetDlgItemTextW(dialog, IDC_CUSTOM_PRESET_NAME, preset.name.c_str());
                SetCustomPresetStatus(dialog, context->page && context->page->persian
                    ? L"\u067e\u0631\u0648\u0641\u0627\u06cc\u0644 \u0628\u0631\u0627\u06cc \u0627\u06cc\u0646 \u06a9\u0627\u0631 \u0627\u0646\u062a\u062e\u0627\u0628 \u0634\u062f."
                    : L"Preset loaded into the current job fields.");
            }
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_SAVE_PRESET && HIWORD(wParam) == BN_CLICKED && context) {
            SaveCustomMediaPreset(dialog, context);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_DELETE_PRESET && HIWORD(wParam) == BN_CLICKED && context) {
            DeleteCustomMediaPreset(dialog, context);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_UNITS && HIWORD(wParam) == CBN_SELCHANGE && context) {
            double widthMm = 0.0, lengthMm = 0.0;
            if (!ReadCustomDimension(dialog, IDC_CUSTOM_WIDTH, context->inches, widthMm) ||
                !ReadCustomDimension(dialog, IDC_CUSTOM_LENGTH, context->inches, lengthMm)) {
                SendDlgItemMessageW(dialog, IDC_CUSTOM_UNITS, CB_SETCURSEL, context->inches ? 1 : 0, 0);
                return TRUE;
            }
            const LRESULT unit = SendDlgItemMessageW(dialog, IDC_CUSTOM_UNITS, CB_GETCURSEL, 0, 0);
            context->inches = unit == 1;
            const DWORD w = static_cast<DWORD>((std::max)(30LL, (std::min)(630LL, std::llround(widthMm))));
            const DWORD h = static_cast<DWORD>((std::max)(30LL, (std::min)(4980LL, std::llround(lengthMm))));
            WriteCustomDimension(dialog, IDC_CUSTOM_WIDTH, w, context->inches);
            WriteCustomDimension(dialog, IDC_CUSTOM_LENGTH, h, context->inches);
            return TRUE;
        }
        if ((LOWORD(wParam) == IDC_CUSTOM_APPLY || LOWORD(wParam) == IDC_CUSTOM_OK) &&
            HIWORD(wParam) == BN_CLICKED) {
            if (!CommitCustomDialog(dialog, context)) {
                MessageBoxW(dialog,
                    L"Enter a valid size. Width must be 30\u2013630 mm and feed length 30\u20134980 mm. Inch values are converted to the nearest millimetre.",
                    L"HOSACO Custom Media Size", MB_OK | MB_ICONWARNING);
                return TRUE;
            }
            if (LOWORD(wParam) == IDC_CUSTOM_OK) EndDialog(dialog, IDOK);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_CANCEL && HIWORD(wParam) == BN_CLICKED) {
            EndDialog(dialog, IDCANCEL);
            return TRUE;
        }
        break;
    case WM_DESTROY:
        SetWindowLongPtrW(dialog, GWLP_USERDATA, 0);
        break;
    }
    return FALSE;
}


void PositionPropertyControl(HWND dialog, int id, int x, int y, int width, int height) {
    HWND control = GetDlgItem(dialog, id);
    if (!control) return;
    SetWindowPos(control, nullptr, x, y, (std::max)(1, width), (std::max)(1, height),
        SWP_NOZORDER | SWP_NOACTIVATE);
}

int PropertyPageDpi(HWND dialog) {
    HDC dc = GetDC(dialog);
    const int dpi = dc ? GetDeviceCaps(dc, LOGPIXELSX) : 96;
    if (dc) ReleaseDC(dialog, dc);
    return dpi > 0 ? dpi : 96;
}

void LayoutHOSACOPropertyPage(HWND dialog, PAGE_CONTEXT* context) {
    if (!dialog || !context) return;
    RECT client{};
    if (!GetClientRect(dialog, &client)) return;
    const int width = client.right - client.left;
    const int height = client.bottom - client.top;
    const int dpi = PropertyPageDpi(dialog);
    const auto scale = [dpi](int value) { return MulDiv(value, dpi, 96); };
    if (width < scale(300) || height < scale(220)) return;

    const int margin = scale(16);
    const int gap = scale(18);
    const int headerY = scale(8);
    const int headerH = scale(24);
    const int panelY = scale(42);
    const int panelBottom = height - margin;
    const int panelHeight = (std::max)(scale(120), panelBottom - panelY);
    const int panelWidth = (std::max)(1, width - margin * 2);
    const int contentX = margin + scale(20);
    const int contentY = panelY + scale(28);
    const int contentRight = width - margin - scale(20);
    const int contentWidth = (std::max)(1, contentRight - contentX);
    const int noteHeight = scale(34);
    const int noteY = (std::max)(contentY + scale(238),
                                 panelBottom - noteHeight - scale(12));
    const bool twoColumns = width >= scale(760);
    const int previewWidth = twoColumns
        ? (std::min)(scale(330), (std::max)(scale(220), contentWidth / 3))
        : contentWidth;
    const int leftWidth = twoColumns
        ? (std::max)(scale(260), contentWidth - previewWidth - gap)
        : contentWidth;
    const int previewX = twoColumns ? contentX + leftWidth + gap : contentX;
    const int previewTitleY = twoColumns ? contentY : contentY + scale(248);
    const int previewY = previewTitleY + scale(22);
    const int previewBottom = twoColumns
        ? noteY - scale(8)
        : noteY - scale(8);
    const int previewHeight = (std::max)(scale(112), previewBottom - previewY);

    PositionPropertyControl(dialog, IDC_BRAND, margin, headerY,
        (std::max)(scale(240), width - margin * 3 - scale(88)), headerH);
    PositionPropertyControl(dialog, IDC_LANGUAGE, width - margin - scale(78),
        headerY - scale(2), scale(78), headerH);
    PositionPropertyControl(dialog,
        context->kind == HOSACO_PAGE_KIND::Advanced ? IDC_TOOL_HEADER : IDC_MEDIA_HEADER,
        margin - scale(2), panelY,
        panelWidth + scale(4), panelHeight);

    if (context->kind == HOSACO_PAGE_KIND::Paper) {
        const int labelH = scale(18);
        const int editH = scale(28);
        int y = contentY;
        PositionPropertyControl(dialog, IDC_PAPER_SIZE_LABEL, contentX, y, leftWidth, labelH);
        PositionPropertyControl(dialog, IDC_PAPER_SIZE, contentX, y + labelH + scale(3),
            leftWidth, editH);
        PositionPropertyControl(dialog, IDC_CUSTOM_SIZE, contentX, y + scale(54),
            (std::min)(scale(230), leftWidth), scale(32));
        y += scale(100);
        PositionPropertyControl(dialog, IDC_MEDIA_CURRENT_LABEL, contentX, y, leftWidth, labelH);
        PositionPropertyControl(dialog, IDC_MEDIA_CURRENT, contentX, y + labelH + scale(3),
            leftWidth, scale(34));
        y += scale(74);
        PositionPropertyControl(dialog, IDC_MATERIAL_LABEL, contentX, y, leftWidth, labelH);
        PositionPropertyControl(dialog, IDC_MATERIAL, contentX, y + labelH + scale(3),
            (std::min)(leftWidth, scale(300)), editH);

        PositionPropertyControl(dialog, IDC_PREVIEW_TITLE, previewX, previewTitleY, previewWidth, labelH);
        PositionPropertyControl(dialog, IDC_PREVIEW, previewX, previewY, previewWidth, previewHeight);
        PositionPropertyControl(dialog, IDC_PREVIEW_NOTE, contentX, noteY, contentWidth, noteHeight);
    } else if (context->kind == HOSACO_PAGE_KIND::Layout) {
        const int labelH = scale(18);
        const int editH = scale(28);
        const int colGap = scale(16);
        const int colW = (std::max)(scale(100), (leftWidth - colGap) / 2);
        const int col2 = contentX + colW + colGap;
        const int row1 = contentY;
        const int row2 = contentY + scale(78);
        const int row3 = contentY + scale(144);
        const int labelGap = scale(3);
        PositionPropertyControl(dialog, IDC_ORIENTATION_LABEL, contentX, row1, colW, labelH);
        PositionPropertyControl(dialog, IDC_ORIENTATION, contentX, row1 + labelH + labelGap, colW, editH);
        PositionPropertyControl(dialog, IDC_ROTATION_LABEL, col2, row1, colW, labelH);
        PositionPropertyControl(dialog, IDC_ROTATION, col2, row1 + labelH + labelGap, colW, editH);

        PositionPropertyControl(dialog, IDC_MIRROR, contentX, row2 + scale(8),
            colW, scale(28));
        PositionPropertyControl(dialog, IDC_PLACEMENT_LABEL, col2, row2, colW, labelH);
        PositionPropertyControl(dialog, IDC_PLACEMENT, col2, row2 + labelH + labelGap, colW, editH);

        const int thirdGap = scale(12);
        const int thirdW = (std::max)(scale(82), (leftWidth - thirdGap * 2) / 3);
        const int third2 = contentX + thirdW + thirdGap;
        const int third3 = third2 + thirdW + thirdGap;
        PositionPropertyControl(dialog, IDC_MARGIN_LABEL, contentX, row3, thirdW, labelH);
        PositionPropertyControl(dialog, IDC_MARGIN, contentX, row3 + labelH + labelGap, thirdW, editH);
        PositionPropertyControl(dialog, IDC_XOFFSET_LABEL, third2, row3, thirdW, labelH);
        PositionPropertyControl(dialog, IDC_XOFFSET, third2, row3 + labelH + labelGap, thirdW, editH);
        PositionPropertyControl(dialog, IDC_YOFFSET_LABEL, third3, row3, thirdW, labelH);
        PositionPropertyControl(dialog, IDC_YOFFSET, third3, row3 + labelH + labelGap, thirdW, editH);

        PositionPropertyControl(dialog, IDC_PREVIEW_TITLE, previewX, previewTitleY, previewWidth, labelH);
        PositionPropertyControl(dialog, IDC_PREVIEW, previewX, previewY, previewWidth, previewHeight);
        PositionPropertyControl(dialog, IDC_PREVIEW_NOTE,
            twoColumns ? contentX : contentX, noteY, twoColumns ? contentWidth : contentWidth, noteHeight);
    } else {
        const int labelH = scale(20);
        const int fieldH = scale(28);
        const int rowGap = scale(30);
        const int valueX = contentX + (std::min)(scale(210), leftWidth / 3);
        const int noteYAdvanced = (std::max)(contentY + scale(210),
            panelBottom - scale(92));
        PositionPropertyControl(dialog, IDC_COPIES_LABEL, contentX, contentY, scale(170), labelH);
        PositionPropertyControl(dialog, IDC_COPIES_VALUE, valueX, contentY - scale(3),
            scale(100), fieldH);
        PositionPropertyControl(dialog, IDC_SPEED_LABEL, contentX, contentY + rowGap, scale(190), labelH);
        PositionPropertyControl(dialog, IDC_SPEED, valueX, contentY + rowGap - scale(3),
            scale(120), fieldH);
        PositionPropertyControl(dialog, IDC_FORCE_LABEL, contentX, contentY + rowGap * 2, scale(190), labelH);
        PositionPropertyControl(dialog, IDC_FORCE, valueX, contentY + rowGap * 2 - scale(3),
            scale(120), fieldH);
        PositionPropertyControl(dialog, IDC_PROTOCOL_NOTE, contentX, noteYAdvanced,
            contentWidth, panelBottom - noteYAdvanced - scale(18));
        PositionPropertyControl(dialog, IDC_COPIES_NOTE, valueX + scale(120),
            contentY - scale(2),
            (std::max)(scale(170), contentWidth - (valueX - contentX) - scale(130)),
            scale(42));
    }
}

void LayoutHOSACODevicePage(HWND dialog) {
    if (!dialog) return;
    RECT client{};
    if (!GetClientRect(dialog, &client)) return;
    const int width = client.right - client.left;
    const int height = client.bottom - client.top;
    const int dpi = PropertyPageDpi(dialog);
    const auto scale = [dpi](int value) { return MulDiv(value, dpi, 96); };
    if (width < scale(300) || height < scale(220)) return;

    const int margin = scale(16);
    const int gap = scale(14);
    const int headerY = scale(8);
    const int panelY = scale(42);
    const int buttonH = scale(30);
    const int buttonGap = scale(10);
    const int buttonY = height - margin - buttonH;
    const int panelBottom = buttonY - scale(44);
    const int panelHeight = (std::max)(scale(180), panelBottom - panelY);
    const int panelWidth = (std::max)(1, width - margin * 2);
    const int colGap = gap;
    const int colW = (panelWidth - colGap) / 2;
    const int leftX = margin;
    const int rightX = leftX + colW + colGap;

    PositionPropertyControl(dialog, IDC_BRAND, margin, headerY,
        width - margin * 3 - scale(88), scale(24));
    PositionPropertyControl(dialog, IDC_DEVICE_LANGUAGE,
        width - margin - scale(78), headerY - scale(2),
        scale(78), scale(28));
    PositionPropertyControl(dialog, IDC_DEVICE_IDENTITY_GROUP, leftX, panelY,
        colW, panelHeight);
    PositionPropertyControl(dialog, IDC_DEVICE_QUEUE_GROUP, rightX, panelY,
        colW, panelHeight);

    const int xInset = scale(16);
    const int labelH = scale(17);
    const int valueH = scale(26);
    const int rowStep = scale(48);
    const int labelX = xInset;
    const int valueX = xInset;
    const int textW = colW - xInset * 2;
    const int firstY = panelY + scale(22);
    const int labelIds[] = {
        IDC_DEVICE_MODEL_LABEL, IDC_DEVICE_DRIVER_LABEL, IDC_DEVICE_VERSION_LABEL,
        IDC_DEVICE_DEVELOPER_LABEL, IDC_DEVICE_WEBSITE_LABEL
    };
    const int valueIds[] = {
        IDC_DEVICE_MODEL, IDC_DEVICE_DRIVER, IDC_DEVICE_VERSION,
        IDC_DEVICE_DEVELOPER, IDC_DEVICE_WEBSITE
    };
    for (int i = 0; i < 5; ++i) {
        const int y = firstY + i * rowStep;
        PositionPropertyControl(dialog, labelIds[i], leftX + labelX, y, textW, labelH);
        PositionPropertyControl(dialog, valueIds[i], leftX + valueX, y + labelH,
            textW, valueH);
    }

    const int queueLabelIds[] = {
        IDC_DEVICE_QUEUE_LABEL, IDC_DEVICE_PORT_LABEL, IDC_DEVICE_QUEUE_STATUS_LABEL,
        IDC_DEVICE_JOBS_LABEL, IDC_DEVICE_SPOOLER_LABEL
    };
    const int queueValueIds[] = {
        IDC_DEVICE_QUEUE, IDC_DEVICE_PORT, IDC_DEVICE_QUEUE_STATUS,
        IDC_DEVICE_JOBS, IDC_DEVICE_SPOOLER
    };
    for (int i = 0; i < 5; ++i) {
        const int y = firstY + i * rowStep;
        PositionPropertyControl(dialog, queueLabelIds[i], rightX + labelX, y, textW, labelH);
        PositionPropertyControl(dialog, queueValueIds[i], rightX + valueX, y + labelH,
            textW, valueH);
    }

    PositionPropertyControl(dialog, IDC_DEVICE_STATUS, margin, panelBottom + scale(8),
        panelWidth, scale(30));
    const int prefsW = scale(150);
    const int queueW = scale(138);
    const int prefsX = width - margin - prefsW;
    const int queueX = prefsX - buttonGap - queueW;
    PositionPropertyControl(dialog, IDC_DEVICE_OPEN_QUEUE, queueX, buttonY, queueW, buttonH);
    PositionPropertyControl(dialog, IDC_DEVICE_PRINT_PREFS, prefsX, buttonY, prefsW, buttonH);
}

INT_PTR CALLBACK HOSACOPageProc(HWND dialog, UINT message, WPARAM wParam, LPARAM lParam) {
    auto* context = reinterpret_cast<PAGE_CONTEXT*>(GetWindowLongPtrW(dialog, GWLP_USERDATA));
    switch (message) {
    case WM_INITDIALOG: {
        EnsureBrushes();
        auto* page = reinterpret_cast<PROPSHEETPAGEW*>(lParam);
        context = page ? reinterpret_cast<PAGE_CONTEXT*>(page->lParam) : nullptr;
        SetWindowLongPtrW(dialog, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(context));
        if (!context || !context->settings) return FALSE;
        const auto& settings = *context->settings;
        context->pendingWidthMm = settings.mediaWidthMm;
        context->pendingLengthMm = settings.mediaLengthMm;
        if (context->publicSettings && (context->publicSettings->dmFields & DM_ORIENTATION) &&
            context->publicSettings->dmOrientation == DMORIENT_LANDSCAPE)
            context->pendingOrientation = DMORIENT_LANDSCAPE;

        if (context->kind == HOSACO_PAGE_KIND::Paper) {
            const wchar_t* paperSizes[] = {L"User-defined roll (CUSTOMSIZE)"};
            const wchar_t* materials[] = {L"General", L"Vinyl", L"Paper", L"Heat transfer", L"Other"};
            FillCombo(dialog, IDC_PAPER_SIZE, paperSizes, _countof(paperSizes), 0);
            FillCombo(dialog, IDC_MATERIAL, materials, _countof(materials),
                static_cast<int>(settings.materialProfile));
            SetMediaSummary(dialog, context);
        } else if (context->kind == HOSACO_PAGE_KIND::Layout) {
            const wchar_t* orientations[] = {L"Portrait", L"Landscape"};
            const wchar_t* rotations[] = {L"0\u00b0 \u00b7 Width X / Feed Y", L"90\u00b0 clockwise"};
            const wchar_t* placements[] = {L"Start edge (head-stop origin)", L"Center on sheet", L"Fit to sheet"};
            FillCombo(dialog, IDC_ORIENTATION, orientations, _countof(orientations),
                context->pendingOrientation == DMORIENT_LANDSCAPE ? 1 : 0);
            FillCombo(dialog, IDC_ROTATION, rotations, _countof(rotations),
                settings.rotationDegrees == 90 ? 1 : 0);
            FillCombo(dialog, IDC_PLACEMENT, placements, _countof(placements),
                static_cast<int>(settings.placementMode));
            CheckDlgButton(dialog, IDC_MIRROR, settings.mirrorWidth ? BST_CHECKED : BST_UNCHECKED);
            SetDlgItemInt(dialog, IDC_MARGIN, settings.marginMm, FALSE);
            SetDlgItemInt(dialog, IDC_XOFFSET, static_cast<UINT>(settings.offsetXmm), TRUE);
            SetDlgItemInt(dialog, IDC_YOFFSET, static_cast<UINT>(settings.offsetYmm), TRUE);
        } else {
            SetDlgItemTextW(dialog, IDC_COPIES_VALUE, L"1");
            EnableWindow(GetDlgItem(dialog, IDC_SPEED), FALSE);
            EnableWindow(GetDlgItem(dialog, IDC_FORCE), FALSE);
        }

        UpdateLanguage(dialog, context->persian, context->kind);
        LayoutHOSACOPropertyPage(dialog, context);
        if (context->kind == HOSACO_PAGE_KIND::Paper || context->kind == HOSACO_PAGE_KIND::Layout)
            InvalidateRect(GetDlgItem(dialog, IDC_PREVIEW), nullptr, TRUE);
        context->initializing = false;
        return TRUE;
    }
    case WM_SIZE:
    case WM_DPICHANGED:
        if (context) {
            LayoutHOSACOPropertyPage(dialog, context);
            if (context->kind == HOSACO_PAGE_KIND::Paper || context->kind == HOSACO_PAGE_KIND::Layout)
                InvalidateRect(GetDlgItem(dialog, IDC_PREVIEW), nullptr, TRUE);
        }
        return TRUE;
    case WM_COMMAND:
        if (context && !context->initializing) {
            const int commandId = LOWORD(wParam);
            const int notificationCode = HIWORD(wParam);
            const bool paperSettingChanged =
                context->kind == HOSACO_PAGE_KIND::Paper &&
                ((commandId == IDC_PAPER_SIZE && notificationCode == CBN_SELCHANGE) ||
                 (commandId == IDC_MATERIAL && notificationCode == CBN_SELCHANGE));
            const bool layoutSettingChanged =
                context->kind == HOSACO_PAGE_KIND::Layout &&
                ((commandId == IDC_ORIENTATION && notificationCode == CBN_SELCHANGE) ||
                 (commandId == IDC_ROTATION && notificationCode == CBN_SELCHANGE) ||
                 (commandId == IDC_PLACEMENT && notificationCode == CBN_SELCHANGE) ||
                 (commandId == IDC_MIRROR && notificationCode == BN_CLICKED) ||
                 ((commandId == IDC_MARGIN || commandId == IDC_XOFFSET || commandId == IDC_YOFFSET) &&
                  notificationCode == EN_CHANGE));
            if (paperSettingChanged || layoutSettingChanged)
                MarkPropertyPageChanged(dialog);
        }
        if (LOWORD(wParam) == IDC_LANGUAGE && HIWORD(wParam) == BN_CLICKED && context) {
            context->persian = !context->persian;
            UpdateLanguage(dialog, context->persian, context->kind);
            LayoutHOSACOPropertyPage(dialog, context);
            InvalidateRect(GetDlgItem(dialog, IDC_PREVIEW), nullptr, TRUE);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_CUSTOM_SIZE && HIWORD(wParam) == BN_CLICKED && context &&
            context->kind == HOSACO_PAGE_KIND::Paper) {
            CUSTOM_SIZE_CONTEXT custom{context, false};
            const DWORD previousWidthMm = context->pendingWidthMm;
            const DWORD previousLengthMm = context->pendingLengthMm;
            TraceOemUi(L"CustomMediaSize: entering DialogBoxParamW");
            SetLastError(ERROR_SUCCESS);
            const INT_PTR modalResult = DialogBoxParamW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_CUSTOM_SIZE),
                dialog, CustomMediaSizeProc, reinterpret_cast<LPARAM>(&custom));
            if (modalResult == -1) {
                wchar_t trace[256]{};
                StringCchPrintfW(trace, _countof(trace),
                    L"CustomMediaSize: DialogBoxParamW failed; GetLastError=%lu",
                    static_cast<unsigned long>(GetLastError()));
                TraceOemUi(trace);
            } else {
                TraceOemUi(L"CustomMediaSize: DialogBoxParamW returned after dialog closed");
            }
            SetMediaSummary(dialog, context);
            InvalidateRect(GetDlgItem(dialog, IDC_PREVIEW), nullptr, TRUE);
            if (modalResult != -1 &&
                (context->pendingWidthMm != previousWidthMm ||
                 context->pendingLengthMm != previousLengthMm)) {
                TraceOemUi(L"CustomMediaSize: pending media changed; notifying CPSUI property sheet after modal close.");
                MarkPropertyPageChanged(dialog);
            }
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_MARGIN || LOWORD(wParam) == IDC_XOFFSET ||
            LOWORD(wParam) == IDC_YOFFSET || LOWORD(wParam) == IDC_MIRROR ||
            LOWORD(wParam) == IDC_ORIENTATION || LOWORD(wParam) == IDC_ROTATION ||
            LOWORD(wParam) == IDC_PLACEMENT) {
            HWND preview = GetDlgItem(dialog, IDC_PREVIEW);
            if (preview) InvalidateRect(preview, nullptr, TRUE);
        }
        break;
    case WM_DRAWITEM:
        if (wParam == IDC_PREVIEW) {
            DrawPreview(reinterpret_cast<const DRAWITEMSTRUCT*>(lParam), dialog, context);
            return TRUE;
        }
        break;
    case WM_CTLCOLORSTATIC: {
        HDC dc = reinterpret_cast<HDC>(wParam);
        HWND control = reinterpret_cast<HWND>(lParam);
        const int id = GetDlgCtrlID(control);
        if (id == IDC_PROTOCOL_NOTE || id == IDC_PREVIEW_NOTE) {
            SetTextColor(dc, RGB(111, 126, 143));
            SetBkMode(dc, TRANSPARENT);
            return reinterpret_cast<INT_PTR>(GetSysColorBrush(COLOR_WINDOW));
        }
        SetTextColor(dc, RGB(38, 56, 76));
        SetBkMode(dc, TRANSPARENT);
        return reinterpret_cast<INT_PTR>(GetSysColorBrush(COLOR_WINDOW));
    }
    case WM_CTLCOLOREDIT: {
        HDC dc = reinterpret_cast<HDC>(wParam);
        SetTextColor(dc, RGB(29, 55, 84));
        SetBkColor(dc, RGB(247, 250, 253));
        return reinterpret_cast<INT_PTR>(g_editBrush ? g_editBrush : GetSysColorBrush(COLOR_WINDOW));
    }
    case WM_NOTIFY: {
        auto* notification = reinterpret_cast<NMHDR*>(lParam);
        if (notification && notification->code == PSN_APPLY) {
            if (!context || !context->settings) {
                SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                return TRUE;
            }
            HOSACO_PRIVATE_DEVMODE candidate = *context->settings;
            if (!ReadSettingsFromDialog(dialog, candidate, context)) {
                MessageBoxW(dialog,
                    L"Check custom media (width 30\u2013630 mm, feed length 30\u20134980 mm), margin (0\u2013100 mm), and offsets (\u00b11000 mm).",
                    L"HOSACO Printer Properties", MB_OK | MB_ICONWARNING);
                SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                return TRUE;
            }
            *context->settings = candidate;
            if (context->kind == HOSACO_PAGE_KIND::Paper) {
                wchar_t applyTrace[160]{};
                StringCchPrintfW(applyTrace, _countof(applyTrace),
                    L"PSN_APPLY committed HOSACO paper media: X=%lu mm, Y=%lu mm",
                    static_cast<unsigned long>(candidate.mediaWidthMm),
                    static_cast<unsigned long>(candidate.mediaLengthMm));
                TraceOemUi(applyTrace);
            }
            if (context->kind == HOSACO_PAGE_KIND::Paper) {
                if (!context->publicSettings) {
                    TraceOemUi(L"PSN_APPLY paper media: public DEVMODE pointer is NULL; only the private OEM DEVMODE was updated.");
                } else {
                    auto* publicMode = reinterpret_cast<DEVMODEW*>(context->publicSettings);
                    wchar_t beforeTrace[320]{};
                    StringCchPrintfW(beforeTrace, ARRAYSIZE(beforeTrace),
                        L"PSN_APPLY public DEVMODE before media update: pointer=%p; dmSize=%u; dmDriverExtra=%u; dmFields=0x%08lX; paperSize=%d; paperWidth=%d; paperLength=%d",
                        publicMode, publicMode->dmSize, publicMode->dmDriverExtra,
                        static_cast<unsigned long>(publicMode->dmFields),
                        publicMode->dmPaperSize, publicMode->dmPaperWidth, publicMode->dmPaperLength);
                    TraceOemUi(beforeTrace);
                    if (!ApplyMediaSizeToPublicDevmode(
                            publicMode, candidate, context->printerHandle)) {
                        MessageBoxW(dialog,
                            L"Windows could not register or verify the named form for this long roll. Open Printer Properties with permission to manage this printer, then apply the size again.",
                            L"HOSACO Long-roll Form", MB_OK | MB_ICONERROR);
                        SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                        return TRUE;
                    }
                    wchar_t afterTrace[320]{};
                    StringCchPrintfW(afterTrace, ARRAYSIZE(afterTrace),
                        L"PSN_APPLY public DEVMODE after media update: pointer=%p; dmSize=%u; dmDriverExtra=%u; dmFields=0x%08lX; paperSize=%d; paperWidth=%d; paperLength=%d",
                        publicMode, publicMode->dmSize, publicMode->dmDriverExtra,
                        static_cast<unsigned long>(publicMode->dmFields),
                        publicMode->dmPaperSize, publicMode->dmPaperWidth, publicMode->dmPaperLength);
                    TraceOemUi(afterTrace);

                    // The OEM page's public DEVMODE is a working buffer owned by
                    // the property-sheet host. Do not rely on every host to persist
                    // that buffer after CPSUI closes. Store it as this user's
                    // per-printer default (PRINTER_INFO_9); this does not change
                    // the machine-wide defaults for other users.
                    if (!context->printerHandle) {
                        TraceOemUi(L"PSN_APPLY could not persist per-user DEVMODE: printer handle is null.");
                        MessageBoxW(dialog,
                            L"Windows did not provide a printer handle, so the custom paper size could not be saved for this Windows user.",
                            L"HOSACO Paper Size", MB_OK | MB_ICONERROR);
                        SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                        return TRUE;
                    }
                    PRINTER_INFO_9 userDefault{};
                    userDefault.pDevMode = publicMode;
                    SetLastError(ERROR_SUCCESS);
                    if (!SetPrinterW(context->printerHandle, 9,
                            reinterpret_cast<LPBYTE>(&userDefault), 0)) {
                        const DWORD saveError = GetLastError();
                        wchar_t saveTrace[224]{};
                        StringCchPrintfW(saveTrace, ARRAYSIZE(saveTrace),
                            L"PSN_APPLY SetPrinter(PRINTER_INFO_9) failed: Win32 error %lu; media=%lu x %lu mm",
                            static_cast<unsigned long>(saveError),
                            static_cast<unsigned long>(candidate.mediaWidthMm),
                            static_cast<unsigned long>(candidate.mediaLengthMm));
                        TraceOemUi(saveTrace);
                        MessageBoxW(dialog,
                            L"Windows could not save this paper size in the current user's printer preferences. Check access to this printer and apply the size again.",
                            L"HOSACO Paper Size", MB_OK | MB_ICONERROR);
                        SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                        return TRUE;
                    }
                    wchar_t savedTrace[224]{};
                    StringCchPrintfW(savedTrace, ARRAYSIZE(savedTrace),
                        L"PSN_APPLY persisted per-user DEVMODE through PRINTER_INFO_9: X=%lu mm, Y=%lu mm; public flags=0x%08lX; paperSize=%d; paperWidth=%d; paperLength=%d",
                        static_cast<unsigned long>(candidate.mediaWidthMm),
                        static_cast<unsigned long>(candidate.mediaLengthMm),
                        static_cast<unsigned long>(publicMode->dmFields),
                        publicMode->dmPaperSize, publicMode->dmPaperWidth, publicMode->dmPaperLength);
                    TraceOemUi(savedTrace);
                }
            }
            if (context->kind == HOSACO_PAGE_KIND::Layout && context->publicSettings) {
                context->publicSettings->dmFields |= DM_ORIENTATION;
                context->publicSettings->dmOrientation = context->pendingOrientation;
            }
            SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_NOERROR);
            return TRUE;
        }
        break;
    }
    case WM_DESTROY:
        if (context) {
            delete context;
            SetWindowLongPtrW(dialog, GWLP_USERDATA, 0);
        }
        break;
    }
    return FALSE;
}

std::wstring FormatQueueStatus(DWORD status, bool persian) {
    if (status == 0)
        return persian ? L"بدون پرچم خطا از Windows" : L"No Windows status flags";

    struct STATUS_TEXT { DWORD flag; const wchar_t* english; const wchar_t* persian; };
    const STATUS_TEXT knownFlags[] = {
        {PRINTER_STATUS_PAUSED, L"Paused", L"متوقف‌شده"},
        {PRINTER_STATUS_ERROR, L"Error", L"خطا"},
        {PRINTER_STATUS_PENDING_DELETION, L"Pending deletion", L"در انتظار حذف"},
        {PRINTER_STATUS_PAPER_JAM, L"Paper jam flag", L"پرچم گیرکردن کاغذ"},
        {PRINTER_STATUS_PAPER_OUT, L"Paper out flag", L"پرچم اتمام کاغذ"},
        {PRINTER_STATUS_MANUAL_FEED, L"Manual feed", L"تغذیه دستی"},
        {PRINTER_STATUS_PAPER_PROBLEM, L"Paper problem", L"مشکل کاغذ"},
        {PRINTER_STATUS_OFFLINE, L"Offline flag", L"پرچم آفلاین صف"},
        {PRINTER_STATUS_IO_ACTIVE, L"I/O active", L"ورودی/خروجی فعال"},
        {PRINTER_STATUS_BUSY, L"Busy", L"مشغول"},
        {PRINTER_STATUS_PRINTING, L"Printing", L"در حال چاپ"},
        {PRINTER_STATUS_OUTPUT_BIN_FULL, L"Output bin full", L"مخزن خروجی پر"},
        {PRINTER_STATUS_NOT_AVAILABLE, L"Not available", L"در دسترس نیست"},
        {PRINTER_STATUS_WAITING, L"Waiting", L"در انتظار"},
        {PRINTER_STATUS_PROCESSING, L"Processing", L"در حال پردازش"},
        {PRINTER_STATUS_INITIALIZING, L"Initializing", L"در حال مقداردهی اولیه"},
        {PRINTER_STATUS_WARMING_UP, L"Warming up", L"در حال آماده‌سازی"},
        {PRINTER_STATUS_TONER_LOW, L"Toner low", L"تونر کم"},
        {PRINTER_STATUS_NO_TONER, L"No toner", L"بدون تونر"},
        {PRINTER_STATUS_PAGE_PUNT, L"Page punt", L"صفحه رد شده"},
        {PRINTER_STATUS_USER_INTERVENTION, L"User intervention", L"نیازمند دخالت کاربر"},
        {PRINTER_STATUS_OUT_OF_MEMORY, L"Out of memory", L"کمبود حافظه"},
        {PRINTER_STATUS_DOOR_OPEN, L"Door open flag", L"پرچم باز بودن در"}
    };

    std::wstring result;
    DWORD recognized = 0;
    for (const auto& item : knownFlags) {
        recognized |= item.flag;
        if ((status & item.flag) != 0) {
            if (!result.empty()) result += L" · ";
            result += persian ? item.persian : item.english;
        }
    }
    const DWORD unknown = status & ~recognized;
    if (unknown != 0) {
        wchar_t text[48]{};
        StringCchPrintfW(text, _countof(text), L"0x%08lX", unknown);
        if (!result.empty()) result += L" · ";
        result += persian ? L"سایر پرچم‌ها: " : L"Other flags: ";
        result += text;
    }
    return result.empty() ? (persian ? L"وضعیت نامشخص Windows" : L"Unclassified Windows status") : result;
}

std::wstring GetDriverPackageVersion(HANDLE printer) {
    DWORD needed = 0;
    SetLastError(ERROR_SUCCESS);
    GetPrinterDriverW(printer, nullptr, 6, nullptr, 0, &needed);
    if (needed < sizeof(DRIVER_INFO_6W))
        return L"Not reported by Windows";

    std::vector<BYTE> buffer(needed);
    if (!GetPrinterDriverW(printer, nullptr, 6, buffer.data(), needed, &needed))
        return L"Not reported by Windows";

    const auto* driver = reinterpret_cast<const DRIVER_INFO_6W*>(buffer.data());
    const ULONGLONG version = driver->dwlDriverVersion;
    if (version == 0)
        return L"Not reported by Windows";

    wchar_t text[64]{};
    StringCchPrintfW(text, _countof(text), L"%u.%u.%u.%u",
        static_cast<unsigned>((version >> 48) & 0xFFFF),
        static_cast<unsigned>((version >> 32) & 0xFFFF),
        static_cast<unsigned>((version >> 16) & 0xFFFF),
        static_cast<unsigned>(version & 0xFFFF));
    return text;
}

void UpdateDeviceLanguage(HWND dialog, bool persian, PAGE_CONTEXT* context) {
    ApplyRtl(dialog, persian);
    SetControlText(dialog, IDC_BRAND, persian
        ? L"HOSACO HC-630  |  اطلاعات دستگاه و صف"
        : L"HOSACO HC-630  |  DEVICE & QUEUE INFORMATION");
    SetControlText(dialog, IDC_DEVICE_IDENTITY_GROUP, persian ? L"هویت دستگاه" : L"DEVICE IDENTITY");
    SetControlText(dialog, IDC_DEVICE_QUEUE_GROUP, persian ? L"صف چاپ Windows" : L"WINDOWS PRINT QUEUE");
    SetControlText(dialog, IDC_DEVICE_MODEL_LABEL, persian ? L"مدل" : L"Model");
    SetControlText(dialog, IDC_DEVICE_DRIVER_LABEL, persian ? L"درایور نصب‌شده" : L"Installed driver");
    SetControlText(dialog, IDC_DEVICE_VERSION_LABEL, persian ? L"نسخهٔ بستهٔ درایور" : L"Driver package version");
    SetControlText(dialog, IDC_DEVICE_DEVELOPER_LABEL, persian ? L"توسعه‌دهنده" : L"Developer");
    SetControlText(dialog, IDC_DEVICE_WEBSITE_LABEL, persian ? L"وب‌سایت" : L"Website");
    SetControlText(dialog, IDC_DEVICE_QUEUE_LABEL, persian ? L"نام صف چاپ" : L"Queue name");
    SetControlText(dialog, IDC_DEVICE_PORT_LABEL, persian ? L"پورت صف" : L"Queue port");
    SetControlText(dialog, IDC_DEVICE_QUEUE_STATUS_LABEL, persian ? L"وضعیت صف Windows" : L"Windows queue status");
    SetControlText(dialog, IDC_DEVICE_JOBS_LABEL, persian ? L"کارهای در انتظار" : L"Pending jobs");
    SetControlText(dialog, IDC_DEVICE_SPOOLER_LABEL, persian ? L"پردازشگر چاپ / نوع داده" : L"Print processor / data type");
    SetControlText(dialog, IDC_DEVICE_STATUS, persian
        ? L"وضعیت سخت‌افزاری پلاتر بررسی نمی‌شود؛ وضعیت بالا فقط از صف چاپ Windows خوانده شده است."
        : L"Plotter hardware status is not queried. The status above is read only from the Windows print queue.");
    SetControlText(dialog, IDC_DEVICE_OPEN_QUEUE, persian ? L"بازکردن صف چاپ" : L"Open Print Queue");
    SetControlText(dialog, IDC_DEVICE_PRINT_PREFS, persian ? L"تنظیمات چاپ..." : L"Printing Preferences...");
    if (context && context->queueMetadataRead)
        SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, FormatQueueStatus(context->queueStatusFlags, persian));
    SetControlText(dialog, IDC_DEVICE_LANGUAGE, persian ? L"EN" : L"FA");
}

INT_PTR CALLBACK HOSACODevicePageProc(HWND dialog, UINT message, WPARAM wParam, LPARAM lParam) {
    auto* context = reinterpret_cast<PAGE_CONTEXT*>(GetWindowLongPtrW(dialog, GWLP_USERDATA));
    switch (message) {
    case WM_INITDIALOG: {
        auto* page = reinterpret_cast<PROPSHEETPAGEW*>(lParam);
        context = page ? reinterpret_cast<PAGE_CONTEXT*>(page->lParam) : nullptr;
        SetWindowLongPtrW(dialog, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(context));
        if (!context) return FALSE;

        SetDeviceText(dialog, IDC_DEVICE_MODEL, L"HOSACO HC-630");
        SetDeviceText(dialog, IDC_DEVICE_QUEUE, L"Unavailable");
        SetDeviceText(dialog, IDC_DEVICE_DRIVER, L"Unavailable");
        SetDeviceText(dialog, IDC_DEVICE_VERSION, L"Not reported by Windows");
        SetDeviceText(dialog, IDC_DEVICE_PORT, L"Unavailable");
        SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, L"Queue information unavailable");
        SetDeviceText(dialog, IDC_DEVICE_JOBS, L"Unavailable");
        SetDeviceText(dialog, IDC_DEVICE_SPOOLER, L"Unavailable");
        SetDeviceText(dialog, IDC_DEVICE_DEVELOPER, L"Ehsan Ahangar");

        HANDLE printer = nullptr;
        if (context->printerName.empty()) {
            SetDeviceText(dialog, IDC_DEVICE_QUEUE, L"Unavailable");
            SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, L"Windows did not provide a printer queue name");
        } else if (!OpenPrinterW(context->printerName.data(), &printer, nullptr)) {
            const DWORD error = GetLastError();
            SetDeviceText(dialog, IDC_DEVICE_QUEUE, context->printerName);
            wchar_t message[128]{};
            StringCchPrintfW(message, _countof(message), L"Cannot open Windows queue (error %lu)", error);
            SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, message);
        } else {
            DWORD needed = 0;
            SetLastError(ERROR_SUCCESS);
            GetPrinterW(printer, 2, nullptr, 0, &needed);
            if (needed >= sizeof(PRINTER_INFO_2W)) {
                std::vector<BYTE> buffer(needed);
                if (GetPrinterW(printer, 2, buffer.data(), needed, &needed)) {
                    const auto* info = reinterpret_cast<const PRINTER_INFO_2W*>(buffer.data());
                    if (info->pPrinterName) SetDeviceText(dialog, IDC_DEVICE_QUEUE, info->pPrinterName);
                    if (info->pDriverName) SetDeviceText(dialog, IDC_DEVICE_DRIVER, info->pDriverName);
                    if (info->pPortName) SetDeviceText(dialog, IDC_DEVICE_PORT, info->pPortName);
                    context->queueStatusFlags = info->Status;
                    context->queueMetadataRead = true;
                    SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, FormatQueueStatus(info->Status, context->persian));
                    wchar_t jobs[32]{};
                    StringCchPrintfW(jobs, _countof(jobs), L"%lu", info->cJobs);
                    SetDeviceText(dialog, IDC_DEVICE_JOBS, jobs);

                    std::wstring spooler = info->pPrintProcessor ? info->pPrintProcessor : L"Unknown";
                    spooler += L" / ";
                    spooler += info->pDatatype ? info->pDatatype : L"Unknown";
                    SetDeviceText(dialog, IDC_DEVICE_SPOOLER, spooler);
                } else {
                    const DWORD error = GetLastError();
                    wchar_t message[128]{};
                    StringCchPrintfW(message, _countof(message), L"Cannot read queue (error %lu)", error);
                    SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, message);
                }
            } else {
                const DWORD error = GetLastError();
                wchar_t message[128]{};
                StringCchPrintfW(message, _countof(message), L"Queue metadata unavailable (error %lu)", error);
                SetDeviceText(dialog, IDC_DEVICE_QUEUE_STATUS, message);
            }

            SetDeviceText(dialog, IDC_DEVICE_VERSION, GetDriverPackageVersion(printer));
            ClosePrinter(printer);
        }

        SetDeviceText(dialog, IDC_DEVICE_WEBSITE, L"https://ashkghalam.ir");
        UpdateDeviceLanguage(dialog, context->persian, context);
        LayoutHOSACODevicePage(dialog);
        return TRUE;
    }
    case WM_SIZE:
    case WM_DPICHANGED:
        LayoutHOSACODevicePage(dialog);
        return TRUE;
    case WM_COMMAND:
        if (LOWORD(wParam) == IDC_DEVICE_LANGUAGE && HIWORD(wParam) == BN_CLICKED && context) {
            context->persian = !context->persian;
            UpdateDeviceLanguage(dialog, context->persian, context);
            LayoutHOSACODevicePage(dialog);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_DEVICE_PRINT_PREFS && HIWORD(wParam) == BN_CLICKED && context) {
            TraceOemUi(L"IPrintOemUI Device page: Printing Preferences button clicked");
            if (context->printerName.empty()) {
                MessageBoxW(dialog, L"Windows did not provide a printer queue name.", L"HOSACO HC-630", MB_OK | MB_ICONWARNING);
                TraceOemUi(L"Printing Preferences launch skipped: printer queue name unavailable");
                return TRUE;
            }
            HANDLE printer = nullptr;
            if (!OpenPrinterW(context->printerName.data(), &printer, nullptr)) {
                const DWORD error = GetLastError();
                wchar_t detail[160]{};
                StringCchPrintfW(detail, _countof(detail),
                    L"Printing Preferences OpenPrinter failed: Win32 %lu", error);
                TraceOemUi(detail);
                const std::wstring message = L"Windows could not open this printer queue. Win32 error: " + std::to_wstring(error);
                MessageBoxW(dialog, message.c_str(), L"HOSACO HC-630", MB_OK | MB_ICONWARNING);
                return TRUE;
            }
            ClosePrinter(printer);

            // Use the documented Windows PrintUIEntry route. /e opens Printing
            // Preferences for the named queue, in a separate Windows property sheet.
            const std::wstring arguments =
                L"printui.dll,PrintUIEntry /e /n \"" + context->printerName + L"\"";
            const HINSTANCE launched = ShellExecuteW(
                dialog, L"open", L"rundll32.exe", arguments.c_str(), nullptr, SW_SHOWNORMAL);
            const INT_PTR launchCode = reinterpret_cast<INT_PTR>(launched);
            if (launchCode <= 32) {
                wchar_t detail[160]{};
                StringCchPrintfW(detail, _countof(detail),
                    L"PrintUIEntry /e launch failed: ShellExecute code %lld",
                    static_cast<long long>(launchCode));
                TraceOemUi(detail);
                const std::wstring message =
                    L"Windows could not open Printing Preferences. Shell error: " + std::to_wstring(launchCode);
                MessageBoxW(dialog, message.c_str(), L"HOSACO HC-630", MB_OK | MB_ICONWARNING);
            } else {
                TraceOemUi(L"Printing Preferences launched via PrintUIEntry /e");
            }
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_DEVICE_OPEN_QUEUE && HIWORD(wParam) == BN_CLICKED && context) {
            if (context->printerName.empty()) {
                MessageBoxW(dialog, L"Printer queue name is unavailable.", L"HOSACO HC-630", MB_OK | MB_ICONWARNING);
                return TRUE;
            }
            const std::wstring arguments = L"printui.dll,PrintUIEntry /o /n \"" + context->printerName + L"\"";
            const HINSTANCE opened = ShellExecuteW(dialog, L"open", L"rundll32.exe",
                arguments.c_str(), nullptr, SW_SHOWNORMAL);
            if (reinterpret_cast<INT_PTR>(opened) <= 32) {
                const std::wstring message = L"Windows could not open the print queue window. Shell error: " +
                    std::to_wstring(reinterpret_cast<INT_PTR>(opened));
                MessageBoxW(dialog, message.c_str(), L"HOSACO HC-630", MB_OK | MB_ICONWARNING);
            }
            return TRUE;
        }
        break;
    case WM_DESTROY:
        delete context;
        SetWindowLongPtrW(dialog, GWLP_USERDATA, 0);
        break;
    }
    return FALSE;
}

class HosacoPlugin final : public IPrintOemUI, public IPrintOemPrintTicketProvider {
public:
    HosacoPlugin() { InterlockedIncrement(&g_objectCount); }
    ~HosacoPlugin() {
        // Unidrv publishes helper interfaces during provider/UI initialization.
        // The OEM plug-in owns a reference after accepting each publication and
        // must release it only when this COM object is destroyed.
        IUnknown* ticketHelper = static_cast<IUnknown*>(InterlockedExchangePointer(
            reinterpret_cast<PVOID volatile*>(&printTicketHelper_), nullptr));
        if (ticketHelper) ticketHelper->Release();
        InterlockedDecrement(&g_objectCount);
    }

    static HRESULT RetainPublishedHelper(IUnknown* helper, IUnknown* volatile* slot) noexcept {
        if (!helper || !slot) return E_POINTER;
        helper->AddRef();
        IUnknown* previous = static_cast<IUnknown*>(InterlockedCompareExchangePointer(
            reinterpret_cast<PVOID volatile*>(slot), helper, nullptr));
        if (previous) {
            helper->Release();
            // The same helper can be published more than once for the same
            // object; different objects are not valid for one provider instance.
            return previous == helper ? S_OK : E_UNEXPECTED;
        }
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == IID_IUnknown || iid == IID_IPrintOemUI)
            *object = static_cast<IPrintOemUI*>(this);
        else if (iid == IID_IPrintOemPrintTicketProvider) {
#if defined(HOSACO_DISABLE_PRINTTICKET_PROVIDER) || defined(HOSACO_DISABLE_PRINTTICKET_INTERFACE_ONLY)
            TraceOemUi(L"QueryInterface(IPrintOemPrintTicketProvider) denied: diagnostic build");
            return E_NOINTERFACE;
#else
            *object = static_cast<IPrintOemPrintTicketProvider*>(this);
#endif
        } else
            return E_NOINTERFACE;
        AddRef();
        if (iid == IID_IPrintOemUI) TraceOemUi(L"QueryInterface(IPrintOemUI) returned S_OK");
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&references_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG remaining = static_cast<ULONG>(InterlockedDecrement(&references_));
        if (!remaining) delete this;
        return remaining;
    }

    HRESULT STDMETHODCALLTYPE GetInfo(DWORD mode, PVOID buffer, DWORD size, PDWORD needed) override {
        wchar_t trace[160]{};
        _snwprintf_s(trace, ARRAYSIZE(trace), _TRUNCATE,
            L"IPrintOemUI::GetInfo mode=%lu buffer=%s size=%lu",
            mode, buffer ? L"non-null" : L"null", size);
        TraceOemUi(trace);
        if (!needed) return E_POINTER;

        DWORD value = 0;
        switch (mode) {
        case OEMGI_GETSIGNATURE:
            value = kSignature;
            break;
        case OEMGI_GETVERSION:
            value = kVersion;
            break;
        case OEMGI_GETREQUESTEDHELPERINTERFACES:
            // Request the print-core helper interfaces. Unidrv publishes the
            // helper object through PublishDriverInterface; the OEM UI plug-in
            // needs this contract even when its current pages use private data.
            value = OEMPUBLISH_IPRINTCOREHELPER;
            break;
        default:
            *needed = 0;
            return E_NOTIMPL;
        }

        *needed = sizeof(DWORD);
        // Unidrv can first query the required byte count with a null buffer.
        // Microsoft specifies S_OK for this size-query call; returning
        // ERROR_INSUFFICIENT_BUFFER here can prevent the OEM UI plug-in loading.
        if (!buffer) return S_OK;
        if (size < sizeof(DWORD)) return E_FAIL;

        *static_cast<DWORD*>(buffer) = value;
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE DevMode(DWORD mode, POEMDMPARAM p) override {
        HRESULT hr = S_OK;
        const DWORD bufferSize = p ? p->cbBufSize : 0;
        const void* input = p ? p->pOEMDMIn : nullptr;
        void* output = p ? p->pOEMDMOut : nullptr;
        if (!p) {
            hr = E_POINTER;
        } else if (mode == OEMDM_SIZE) {
            p->cbBufSize = sizeof(HOSACO_PRIVATE_DEVMODE);
        } else if (mode == OEMDM_DEFAULT) {
            if (!p->pOEMDMOut || p->cbBufSize < sizeof(HOSACO_PRIVATE_DEVMODE)) hr = E_INVALIDARG;
            else SetDefaults(*reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMOut));
        } else if (mode == OEMDM_CONVERT || mode == OEMDM_MERGE) {
            if (!p->pOEMDMOut || p->cbBufSize < sizeof(HOSACO_PRIVATE_DEVMODE)) hr = E_INVALIDARG;
            else CopySettings(reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMOut),
                              reinterpret_cast<const HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMIn));
        } else {
            hr = E_INVALIDARG;
        }

        wchar_t trace[320]{};
        StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"IPrintOemUI::DevMode mode=%lu cbBufSize=%lu input=%p output=%p HRESULT=0x%08lX",
            mode, bufferSize, input, output, static_cast<unsigned long>(hr));
        TraceOemUi(trace);
        TraceOemResult(L"IPrintOemUI::DevMode", hr);
        return hr;
    }

    HRESULT STDMETHODCALLTYPE PublishDriverInterface(IUnknown* driverInterface) override {
        if (!driverInterface) {
            TraceOemUi(L"IPrintOemUI::PublishDriverInterface received null");
            return E_POINTER;
        }
        // This UI plug-in does not call IPrintCoreHelperUni. Do not retain an
        // unused published helper: Unidrv can publish a different helper object
        // to the same UI instance during property-sheet initialization.
        TraceOemUi(L"IPrintOemUI::PublishDriverInterface received unused IPrintCoreHelperUni.");
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE CommonUIProp(DWORD, POEMCUIPPARAM) override { return E_NOTIMPL; }

    HRESULT STDMETHODCALLTYPE DocumentPropertySheets(PPROPSHEETUI_INFO info, LPARAM lParam) override {
        UNREFERENCED_PARAMETER(lParam);
        if (info) {
            wchar_t trace[128]{};
            _snwprintf_s(trace, ARRAYSIZE(trace), _TRUNCATE,
                L"IPrintOemUI::DocumentPropertySheets reason=%lu", info->Reason);
            TraceOemUi(trace);
        } else {
            TraceOemUi(L"IPrintOemUI::DocumentPropertySheets info=null");
        }
        if (!info || info->Version != PROPSHEETUI_INFO_VERSION) return E_INVALIDARG;
        switch (info->Reason) {
        case PROPSHEETUI_REASON_INIT: {
            auto* params = reinterpret_cast<POEMUIPSPARAM>(info->lParamInit);
            if (!params || !params->pOEMDM || !info->pfnComPropSheet) return E_POINTER;
            auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(params->pOEMDM);
            wchar_t devmodeTrace[256]{};
            StringCchPrintfW(devmodeTrace, ARRAYSIZE(devmodeTrace),
                L"DocumentPropertySheets INIT DEVMODE pointers: pOEMDM=%p; pPublicDM=%p; hPrinter=%p",
                params->pOEMDM, params->pPublicDM, params->hPrinter);
            TraceOemUi(devmodeTrace);
            if (settings->header.dwSignature != kSignature) SetDefaults(*settings);

            struct PAGE_DEFINITION {
                UINT templateId;
                const wchar_t* title;
                HOSACO_PAGE_KIND kind;
            };
            const PAGE_DEFINITION pages[] = {
                {IDD_HOSACO_PAPER, L"HOSACO Paper/Quality", HOSACO_PAGE_KIND::Paper},
                {IDD_HOSACO_LAYOUT, L"HOSACO Layout", HOSACO_PAGE_KIND::Layout},
                {IDD_HOSACO_ADVANCED, L"HOSACO Advanced", HOSACO_PAGE_KIND::Advanced}
            };

            LONG_PTR lastAdded = 0;
            LONG_PTR firstAdded = 0;
            for (const auto& definition : pages) {
                auto* context = new (std::nothrow) PAGE_CONTEXT{
                    settings, params->pPublicDM, false, definition.kind};
                if (!context) return E_OUTOFMEMORY;
                context->printerHandle = params->hPrinter;
                if (params->pPrinterName) context->printerName = params->pPrinterName;

                PROPSHEETPAGEW page{};
                page.dwSize = sizeof(page);
                page.dwFlags = PSP_USETITLE;
                page.hInstance = g_instance;
                page.pszTemplate = MAKEINTRESOURCEW(definition.templateId);
                page.pszTitle = const_cast<LPWSTR>(definition.title);
                page.pfnDlgProc = HOSACOPageProc;
                page.lParam = reinterpret_cast<LPARAM>(context);

                lastAdded = info->pfnComPropSheet(info->hComPropSheet,
                    CPSFUNC_ADD_PROPSHEETPAGE, reinterpret_cast<LPARAM>(&page), 0);
                if (!lastAdded) {
                    delete context;
                    return E_FAIL;
                }
                if (!firstAdded) firstAdded = lastAdded;
            }
            // Open document properties on the HOSACO custom media page so a user can
            // enter the temporary sheet size without hunting through the tabs.
            info->pfnComPropSheet(info->hComPropSheet,
                CPSFUNC_SET_HSTARTPAGE, firstAdded, 0);
            info->Result = lastAdded;
            return S_OK;
        }
        case PROPSHEETUI_REASON_GET_INFO_HEADER: {
            auto* header = reinterpret_cast<PPROPSHEETUI_INFO_HEADER>(lParam);
            if (header) {
                header->pTitle = const_cast<LPWSTR>(L"HOSACO HC-630");
                info->Result = TRUE;
                return S_OK;
            }
            return E_POINTER;
        }
        case PROPSHEETUI_REASON_GET_ICON:
            info->Result = 0;
            return S_OK;
        case PROPSHEETUI_REASON_SET_RESULT:
            info->Result = reinterpret_cast<PSETRESULT_INFO>(lParam)->Result;
            return S_OK;
        case PROPSHEETUI_REASON_DESTROY:
            info->Result = TRUE;
            return S_OK;
        default:
            return E_NOTIMPL;
        }
    }

    HRESULT STDMETHODCALLTYPE DevicePropertySheets(PPROPSHEETUI_INFO info, LPARAM lParam) override {
        UNREFERENCED_PARAMETER(lParam);
        if (info) {
            wchar_t trace[128]{};
            _snwprintf_s(trace, ARRAYSIZE(trace), _TRUNCATE,
                L"IPrintOemUI::DevicePropertySheets reason=%lu", info->Reason);
            TraceOemUi(trace);
        } else {
            TraceOemUi(L"IPrintOemUI::DevicePropertySheets info=null");
        }
        if (!info || info->Version != PROPSHEETUI_INFO_VERSION) return E_INVALIDARG;
        switch (info->Reason) {
        case PROPSHEETUI_REASON_INIT: {
            auto* params = reinterpret_cast<POEMUIPSPARAM>(info->lParamInit);
            if (!params || !params->pPrinterName || !info->pfnComPropSheet) return E_POINTER;
            auto* context = new (std::nothrow) PAGE_CONTEXT{};
            if (!context) return E_OUTOFMEMORY;
            context->printerName = params->pPrinterName;
            context->devicePage = true;
            PROPSHEETPAGEW page{};
            page.dwSize = sizeof(page);
            page.dwFlags = PSP_USETITLE;
            page.hInstance = g_instance;
            page.pszTemplate = MAKEINTRESOURCEW(IDD_HOSACO_DEVICE);
            page.pszTitle = const_cast<LPWSTR>(L"HOSACO Device");
            page.pfnDlgProc = HOSACODevicePageProc;
            page.lParam = reinterpret_cast<LPARAM>(context);
            const LONG_PTR added = info->pfnComPropSheet(info->hComPropSheet,
                CPSFUNC_ADD_PROPSHEETPAGE, reinterpret_cast<LPARAM>(&page), 0);
            if (!added) {
                delete context;
                return E_FAIL;
            }
            info->Result = added;
            return S_OK;
        }
        case PROPSHEETUI_REASON_GET_INFO_HEADER: {
            auto* header = reinterpret_cast<PPROPSHEETUI_INFO_HEADER>(lParam);
            if (header) {
                header->pTitle = const_cast<LPWSTR>(L"HOSACO HC-630");
                info->Result = TRUE;
                return S_OK;
            }
            return E_POINTER;
        }
        case PROPSHEETUI_REASON_GET_ICON:
            info->Result = 0;
            return S_OK;
        case PROPSHEETUI_REASON_SET_RESULT:
            info->Result = reinterpret_cast<PSETRESULT_INFO>(lParam)->Result;
            return S_OK;
        case PROPSHEETUI_REASON_DESTROY:
            info->Result = TRUE;
            return S_OK;
        default:
            return E_NOTIMPL;
        }
    }
    HRESULT STDMETHODCALLTYPE DevQueryPrintEx(POEMUIOBJ, PDEVQUERYPRINT_INFO, PDEVMODE, PVOID) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE DeviceCapabilities(POEMUIOBJ, HANDLE, PWSTR, WORD, PVOID,
        PDEVMODE, PVOID, DWORD previousResult, DWORD* result) override {
        // This OEM UI plug-in does not replace Unidrv's device capabilities.
        // The IPrintOemUI contract requires an unsupported capability query to
        // pass the incoming Unidrv result through rather than returning E_NOTIMPL.
        if (!result) return E_POINTER;
        *result = previousResult;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE UpgradePrinter(DWORD, PBYTE) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE PrinterEvent(PWSTR, INT, DWORD, LPARAM) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE DriverEvent(DWORD, DWORD, LPBYTE, LPARAM) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE QueryColorProfile(HANDLE, POEMUIOBJ, PDEVMODE, PVOID, ULONG, VOID*, ULONG*, FLONG*) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE FontInstallerDlgProc(HWND, UINT, WPARAM, LPARAM) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE UpdateExternalFonts(HANDLE, HANDLE, PWSTR) override { return E_NOTIMPL; }

    HRESULT STDMETHODCALLTYPE GetSupportedVersions(HANDLE, INT** versions, INT* count) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::GetSupportedVersions entered");
        if (!versions || !count) return E_POINTER;
        *versions = static_cast<INT*>(CoTaskMemAlloc(sizeof(INT)));
        if (!*versions) return E_OUTOFMEMORY;
        (*versions)[0] = 1;
        *count = 1;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE BindPrinter(HANDLE, INT version, POEMPTOPTS options, INT* namespaceCount, BSTR** namespaces) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::BindPrinter entered");
        if (!options || !namespaceCount || !namespaces) return E_POINTER;
        *namespaceCount = 0;
        *namespaces = nullptr;
        if (version != 1) return E_VERSION_NOT_SUPPORTED;
#if defined(HOSACO_DIAG_PT_NO_PRIVATE_NAMESPACE)
        TraceOemUi(L"BindPrinter diagnostic: no private namespace; OEMPT_NOSNAPSHOT.");
        *options = OEMPT_NOSNAPSHOT;
        return S_OK;
#else
#if defined(HOSACO_DIAG_PT_USE_DEFAULT_SNAPSHOT)
        *options = OEMPT_DEFAULT;
        TraceOemUi(L"IPrintOemPrintTicketProvider::BindPrinter selected OEMPT_DEFAULT (diagnostic).");
#else
        *options = OEMPT_NOSNAPSHOT;
#endif
        auto* array = static_cast<BSTR*>(CoTaskMemAlloc(sizeof(BSTR)));
        if (!array) return E_OUTOFMEMORY;
        array[0] = SysAllocString(kPrivateNamespace);
        if (!array[0]) { CoTaskMemFree(array); return E_OUTOFMEMORY; }
        *namespaces = array;
        *namespaceCount = 1;
        return S_OK;
#endif
    }
    HRESULT STDMETHODCALLTYPE PublishPrintTicketHelperInterface(IUnknown* helper) override {
#if defined(HOSACO_DIAG_PT_NO_HELPER_RETENTION)
        // Diagnostic: this provider never consumes the UI helper interface.
        // Accept publication without holding an unused COM reference so the
        // print-ticket manager remains the sole owner of its helper lifetime.
        TraceOemUi(helper
            ? L"IPrintOemPrintTicketProvider::PublishPrintTicketHelperInterface accepted without retaining unused helper."
            : L"IPrintOemPrintTicketProvider::PublishPrintTicketHelperInterface received null helper.");
        return helper ? S_OK : E_POINTER;
#else
        const HRESULT hr = RetainPublishedHelper(helper, &printTicketHelper_);
        wchar_t trace[224]{};
        StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"IPrintOemPrintTicketProvider::PublishPrintTicketHelperInterface retained=%u HRESULT=0x%08lX",
            SUCCEEDED(hr) ? 1u : 0u, static_cast<unsigned long>(hr));
        TraceOemUi(trace);
        return hr;
#endif
    }
    HRESULT STDMETHODCALLTYPE QueryDeviceDefaultNamespace(BSTR* namespaceUri) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::QueryDeviceDefaultNamespace entered");
        if (!namespaceUri) return E_POINTER;
#if defined(HOSACO_DIAG_PT_NO_PRIVATE_NAMESPACE)
        *namespaceUri = nullptr;
        TraceOemUi(L"QueryDeviceDefaultNamespace diagnostic: E_NOTIMPL; core default namespace retained.");
        return E_NOTIMPL;
#else
        *namespaceUri = SysAllocString(kPrivateNamespace);
        return *namespaceUri ? S_OK : E_OUTOFMEMORY;
#endif
    }
    HRESULT STDMETHODCALLTYPE ConvertPrintTicketToDevMode(IXMLDOMDocument2* ticket, ULONG cbDevmode,
        PDEVMODE publicMode, ULONG privateSize, PVOID privateMode) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::ConvertPrintTicketToDevMode entered");
        if (!ticket || !publicMode || !privateMode || privateSize < sizeof(HOSACO_PRIVATE_DEVMODE) ||
            cbDevmode < sizeof(DEVMODEW)) return E_INVALIDARG;
        auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(privateMode);
        if (settings->header.dwSignature != kSignature) SetDefaults(*settings);
        const bool privateFeatureRead = ReadPrivateTicketFeature(ticket, *settings);
        DWORD width = 0, length = 0;
        const bool pageMediaSizeRead = ParseTicketMediaSize(ticket, width, length);
        if (pageMediaSizeRead) {
            settings->mediaWidthMm = width;
            settings->mediaLengthMm = length;
        }
        wchar_t conversionTrace[256]{};
        if (SUCCEEDED(StringCchPrintfW(conversionTrace, ARRAYSIZE(conversionTrace),
            L"ConvertPrintTicketToDevMode privateFeatureRead=%u pageMediaSizeRead=%u widthMm=%lu lengthMm=%lu",
            privateFeatureRead ? 1u : 0u, pageMediaSizeRead ? 1u : 0u,
            static_cast<unsigned long>(settings->mediaWidthMm),
            static_cast<unsigned long>(settings->mediaLengthMm)))) {
            TraceOemUi(conversionTrace);
        }
        if (!ValidateSettings(*settings)) SetDefaults(*settings);
        if (!ApplyMediaSizeToPublicDevmode(publicMode, *settings))
            return E_INVALIDARG;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ConvertDevModeToPrintTicket(ULONG cbDevmode, PDEVMODE publicMode,
        ULONG privateSize, PVOID privateMode, IXMLDOMDocument2* ticket) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::ConvertDevModeToPrintTicket entered");
        if (!publicMode || !privateMode || !ticket || privateSize < sizeof(HOSACO_PRIVATE_DEVMODE) ||
            cbDevmode < sizeof(DEVMODEW)) return E_INVALIDARG;
        auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(privateMode);
        if (settings->header.dwSignature != kSignature) SetDefaults(*settings);
        if ((publicMode->dmFields & DM_PAPERWIDTH) && publicMode->dmPaperWidth > 0)
            settings->mediaWidthMm = static_cast<DWORD>((publicMode->dmPaperWidth + 5) / 10);
        if ((publicMode->dmFields & DM_PAPERLENGTH) && publicMode->dmPaperLength > 0)
            settings->mediaLengthMm = static_cast<DWORD>((publicMode->dmPaperLength + 5) / 10);
        if (!ValidateSettings(*settings)) return E_INVALIDARG;
        HRESULT hr = S_OK;
        wchar_t trace[256]{};
#if defined(HOSACO_DIAG_PT_NO_PRIVATE_FEATURE)
        TraceOemUi(L"ConvertDevModeToPrintTicket skipped private feature (diagnostic).");
#else
        hr = SetPrivateTicketFeature(ticket, *settings);
        StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"ConvertDevModeToPrintTicket SetPrivateTicketFeature HRESULT=0x%08lX",
            static_cast<unsigned long>(hr));
        TraceOemUi(trace);
        if (FAILED(hr)) return hr;
#endif
        TracePrintTicketXml(ticket, L"after SetPrivateTicketFeature");
#if defined(HOSACO_DIAG_PT_NO_PAGE_MEDIA_SIZE)
        TraceOemUi(L"ConvertDevModeToPrintTicket skipped PageMediaSize feature (diagnostic).");
#else
        hr = SetPageMediaSizeTicket(ticket, *settings);
        StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"ConvertDevModeToPrintTicket SetPageMediaSizeTicket HRESULT=0x%08lX",
            static_cast<unsigned long>(hr));
        TraceOemUi(trace);
#endif
        TracePrintTicketXml(ticket, L"after SetPageMediaSizeTicket");
        return hr;
    }
    HRESULT STDMETHODCALLTYPE CompletePrintCapabilities(IXMLDOMDocument2* ticket, IXMLDOMDocument2* capabilities) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::CompletePrintCapabilities entered");
        UNREFERENCED_PARAMETER(ticket);
        // A private Feature/Option in a PrintTicket is not supported unless the
        // matching Feature, Option and parameter definitions are exposed here.
#if defined(HOSACO_DIAG_PT_NO_PRIVATE_CAPABILITY)
        TraceOemUi(L"CompletePrintCapabilities skipped private HOSACO capability schema (diagnostic).");
        const HRESULT hr = S_OK;
#else
        const HRESULT hr = EnsurePrivateSettingsCapability(capabilities);
#endif
        wchar_t trace[192]{};
        StringCchPrintfW(trace, ARRAYSIZE(trace),
            L"CompletePrintCapabilities EnsurePrivateSettingsCapability HRESULT=0x%08lX",
            static_cast<unsigned long>(hr));
        TraceOemUi(trace);
        TracePrintCapabilitiesXml(capabilities, L"after EnsurePrivateSettingsCapability");
        return hr;
    }
    HRESULT STDMETHODCALLTYPE ExpandIntentOptions(IXMLDOMDocument2*) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::ExpandIntentOptions entered");
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ValidatePrintTicket(IXMLDOMDocument2* ticket) override {
        TraceOemUi(L"IPrintOemPrintTicketProvider::ValidatePrintTicket entered");
        if (!ticket) {
            TraceOemUi(L"ValidatePrintTicket returning E_POINTER because the ticket document is null.");
            return E_POINTER;
        }

        std::wstring prefix;
        HRESULT hr = FindNamespacePrefix(ticket, kPrivateNamespace, prefix);
        if (hr == HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) {
            // A generic Windows PrintTicket is allowed to omit all HOSACO
            // private settings. Validate only private data that is actually
            // present; do not make unrelated applications fail merely
            // because the HOSACO namespace has not been introduced yet.
            TraceOemUi(L"ValidatePrintTicket accepted generic ticket: HOSACO namespace is absent (S_NO_CONFLICT).");
            return S_NO_CONFLICT;
        }
        if (FAILED(hr)) {
            wchar_t trace[192]{};
            StringCchPrintfW(trace, ARRAYSIZE(trace),
                L"ValidatePrintTicket FindNamespacePrefix failed HRESULT=0x%08lX",
                static_cast<unsigned long>(hr));
            TraceOemUi(trace);
            return hr;
        }

        const std::wstring featureName = prefix + L":" + kPrivateFeatureLocalName;
        IXMLDOMElement* feature = FindFeature(ticket, featureName.c_str());
        if (!feature) {
            TraceOemUi(L"ValidatePrintTicket accepted ticket: HOSACO namespace exists but private Feature is absent (S_NO_CONFLICT).");
            return S_NO_CONFLICT;
        }
        feature->Release();

        HOSACO_PRIVATE_DEVMODE settings;
        SetDefaults(settings);
        // If the private feature is present, every required ParameterInit must
        // exist and satisfy the DEVMODE constraints. Never silently accept a
        // partial or malformed private ticket.
        const bool validPrivateFeature = ReadPrivateTicketFeature(ticket, settings);
        if (!validPrivateFeature) {
            TraceOemUi(L"ValidatePrintTicket rejected private Feature: missing, malformed or out-of-range ParameterInit (E_INVALIDARG).");
            return E_INVALIDARG;
        }
        TraceOemUi(L"ValidatePrintTicket accepted complete HOSACO private Feature (S_NO_CONFLICT).");
        return S_NO_CONFLICT;
    }

private:
    volatile LONG references_{1};
    IUnknown* volatile printTicketHelper_{nullptr};
};

class HosacoClassFactory final : public IClassFactory {
public:
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == IID_IUnknown || iid == IID_IClassFactory) *object = static_cast<IClassFactory*>(this);
        else return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&references_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG remaining = static_cast<ULONG>(InterlockedDecrement(&references_));
        if (!remaining) delete this;
        return remaining;
    }
    HRESULT STDMETHODCALLTYPE CreateInstance(IUnknown* outer, REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        auto* plugin = new (std::nothrow) HosacoPlugin();
        if (!plugin) return E_OUTOFMEMORY;
        const HRESULT hr = plugin->QueryInterface(iid, object);
        plugin->Release();
        return hr;
    }
    HRESULT STDMETHODCALLTYPE LockServer(BOOL lock) override {
        if (lock) InterlockedIncrement(&g_serverLocks);
        else InterlockedDecrement(&g_serverLocks);
        return S_OK;
    }
private:
    volatile LONG references_{1};
};

} // namespace

extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_instance = instance;
        DisableThreadLibraryCalls(instance);
    } else if (reason == DLL_PROCESS_DETACH) {
        if (g_whiteBrush) DeleteObject(g_whiteBrush);
        if (g_navyBrush) DeleteObject(g_navyBrush);
        if (g_editBrush) DeleteObject(g_editBrush);
        g_whiteBrush = g_navyBrush = g_editBrush = nullptr;
    }
    return TRUE;
}

extern "C" HRESULT WINAPI HosacoDllGetClassObject(REFCLSID clsid, REFIID iid, void** object) {
    SetLastError(ERROR_SUCCESS);
    const bool previewRegistered = hosaco::ui::RegisterPdlPreviewCanvas(g_instance);
    const DWORD previewRegistrationError = previewRegistered ? ERROR_SUCCESS : GetLastError();
    TraceOemUi(previewRegistered
        ? L"Preview canvas registration succeeded before OEM property-sheet creation."
        : L"Preview canvas registration failed before OEM property-sheet creation.");
    if (!previewRegistered) {
        wchar_t previewTrace[192]{};
        StringCchPrintfW(previewTrace, ARRAYSIZE(previewTrace),
            L"Preview canvas registration Win32 error=%lu.", previewRegistrationError);
        TraceOemUi(previewTrace);
        // Non-fatal by design: DllGetClassObject also activates the
        // spooler-side IPrintOemPrintTicketProvider, where a usable window
        // station is not guaranteed. Failing activation here would break
        // PrintTicket merge in the print pipeline; the preview page
        // simply fails to create when the class is unavailable.
    }
    TraceOemUi(L"DllGetClassObject invoked");
    if (!object) return E_POINTER;
    *object = nullptr;
#if defined(HOSACO_DISABLE_PRINTTICKET_PROVIDER)
    if (clsid == CLSID_OEMPTPROVIDER) {
        TraceOemUi(L"DllGetClassObject denied CLSID_OEMPTPROVIDER: diagnostic build");
        return CLASS_E_CLASSNOTAVAILABLE;
    }
#endif
    if (clsid != CLSID_OEMUI && clsid != CLSID_OEMPTPROVIDER) return CLASS_E_CLASSNOTAVAILABLE;
    auto* factory = new (std::nothrow) HosacoClassFactory();
    if (!factory) return E_OUTOFMEMORY;
    const HRESULT hr = factory->QueryInterface(iid, object);
    factory->Release();
    return hr;
}

extern "C" HRESULT WINAPI HosacoDllCanUnloadNow() {
    return (g_objectCount == 0 && g_serverLocks == 0) ? S_OK : S_FALSE;
}

extern "C" __declspec(dllexport) HRESULT WINAPI HosacoVerifyPlugin() {
#if defined(HOSACO_DIAGNOSTIC_VERIFY_STAGE)
    InterlockedExchange(&g_verifyFailureStage, 0);
    InterlockedExchange(&g_verifyFailureHresult, S_OK);
#endif
    DWORD verifyFailureStage = 0;
    auto capture = [&](DWORD stage, HRESULT result) noexcept {
        if (FAILED(result) && verifyFailureStage == 0) verifyFailureStage = stage;
    };
    auto finish = [&](DWORD fallbackStage, HRESULT result) noexcept -> HRESULT {
        if (FAILED(result) && verifyFailureStage == 0) verifyFailureStage = fallbackStage;
#if defined(HOSACO_DIAGNOSTIC_VERIFY_STAGE)
        InterlockedExchange(&g_verifyFailureStage, static_cast<LONG>(verifyFailureStage));
        InterlockedExchange(&g_verifyFailureHresult, static_cast<LONG>(result));
#endif
        return result;
    };
    if (!g_instance ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_PAPER), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_LAYOUT), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_ADVANCED), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_CUSTOM_SIZE), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_DEVICE), RT_DIALOG))
        return finish(1, HRESULT_FROM_WIN32(ERROR_RESOURCE_DATA_NOT_FOUND));
    if (!VerifyMediaPresetStorage())
        return finish(2, HRESULT_FROM_WIN32(ERROR_INVALID_DATA));
    if (!VerifyConfiguredDefaultMediaRoundTrip())
        return finish(3, HRESULT_FROM_WIN32(ERROR_INVALID_DATA));

    HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    const bool uninitialize = SUCCEEDED(init);
    if (FAILED(init) && init != RPC_E_CHANGED_MODE) return finish(3, init);
    IClassFactory* factory = nullptr;
    HRESULT hr = HosacoDllGetClassObject(CLSID_OEMUI, IID_IClassFactory, reinterpret_cast<void**>(&factory));
    if (FAILED(hr) || !factory) {
        if (uninitialize) CoUninitialize();
        return finish(4, FAILED(hr) ? hr : E_FAIL);
    }
    IPrintOemUI* ui = nullptr;
    hr = factory->CreateInstance(nullptr, IID_IPrintOemUI, reinterpret_cast<void**>(&ui));
    if (FAILED(hr) || !ui) {
        if (uninitialize) CoUninitialize();
        factory->Release();
        return finish(5, FAILED(hr) ? hr : E_FAIL);
    }
    if (SUCCEEDED(hr) && ui) {
        // Exercise the exact GetInfo size-query contract used by Unidrv before
        // trusting only the class factory/resource checks.
        DWORD required = 0;
        hr = ui->GetInfo(OEMGI_GETSIGNATURE, nullptr, 0, &required);
        if (SUCCEEDED(hr) && required != sizeof(DWORD)) hr = E_FAIL;
        DWORD signature = 0;
        if (SUCCEEDED(hr)) hr = ui->GetInfo(OEMGI_GETSIGNATURE, &signature, sizeof(signature), &required);
        if (SUCCEEDED(hr) && (required != sizeof(DWORD) || signature != kSignature)) hr = E_FAIL;
        capture(6, hr);
        required = 0;
        DWORD version = 0;
        if (SUCCEEDED(hr)) hr = ui->GetInfo(OEMGI_GETVERSION, nullptr, 0, &required);
        if (SUCCEEDED(hr) && required != sizeof(DWORD)) hr = E_FAIL;
        if (SUCCEEDED(hr)) hr = ui->GetInfo(OEMGI_GETVERSION, &version, sizeof(version), &required);
        if (SUCCEEDED(hr) && (required != sizeof(DWORD) || version != kVersion)) hr = E_FAIL;
        capture(7, hr);

        // Validate the helper-interface request that Unidrv uses before
        // publishing IPrintCoreHelperPS / IPrintCoreHelperUni to the plug-in.
        required = 0;
        DWORD helperInterfaces = 0;
        if (SUCCEEDED(hr)) hr = ui->GetInfo(OEMGI_GETREQUESTEDHELPERINTERFACES, nullptr, 0, &required);
        if (SUCCEEDED(hr) && required != sizeof(DWORD)) hr = E_FAIL;
        if (SUCCEEDED(hr)) hr = ui->GetInfo(OEMGI_GETREQUESTEDHELPERINTERFACES,
                                            &helperInterfaces, sizeof(helperInterfaces), &required);
        if (SUCCEEDED(hr) && (required != sizeof(DWORD) ||
                              helperInterfaces != OEMPUBLISH_IPRINTCOREHELPER)) hr = E_FAIL;
        capture(8, hr);

        OEMDMPARAM param{};
        HOSACO_PRIVATE_DEVMODE settings{};
        param.cbBufSize = sizeof(settings);
        param.pOEMDMOut = &settings;
        if (SUCCEEDED(hr)) hr = ui->DevMode(OEMDM_DEFAULT, &param);
        if (SUCCEEDED(hr) && (settings.mediaWidthMm != 630 || settings.mediaLengthMm != 1000 ||
                              settings.mirrorWidth != 0 || settings.marginMm != 0))
            hr = E_FAIL;
        capture(9, hr);

        // DeviceCapabilities must preserve Unidrv's value for capabilities
        // that this plug-in does not customize. E_NOTIMPL is not valid here.
        constexpr DWORD kDeviceCapabilitiesSentinel = 0x13579BDFu;
        DWORD deviceCapabilitiesResult = 0;
        if (SUCCEEDED(hr))
            hr = ui->DeviceCapabilities(nullptr, nullptr, nullptr, 0, nullptr,
                nullptr, nullptr, kDeviceCapabilitiesSentinel, &deviceCapabilitiesResult);
        if (SUCCEEDED(hr) && deviceCapabilitiesResult != kDeviceCapabilitiesSentinel)
            hr = E_FAIL;
        if (SUCCEEDED(hr) && ui->DeviceCapabilities(nullptr, nullptr, nullptr, 0,
                nullptr, nullptr, nullptr, kDeviceCapabilitiesSentinel, nullptr) != E_POINTER)
            hr = E_FAIL;
        capture(10, hr);
#if defined(HOSACO_DISABLE_PRINTTICKET_PROVIDER) || defined(HOSACO_DISABLE_PRINTTICKET_INTERFACE_ONLY)
        // Both diagnostic flavours keep IPrintOemUI and DEVMODE. The broad
        // flavour blocks the provider CLSID; the narrower flavour keeps the
        // factory available but rejects only IID_IPrintOemPrintTicketProvider.
        IPrintOemPrintTicketProvider* provider = nullptr;
        if (SUCCEEDED(hr)) {
            const HRESULT queryResult = ui->QueryInterface(
                IID_IPrintOemPrintTicketProvider, reinterpret_cast<void**>(&provider));
            if (queryResult != E_NOINTERFACE || provider) hr = E_FAIL;
        }
        capture(11, hr);
#if defined(HOSACO_DISABLE_PRINTTICKET_PROVIDER)
        if (SUCCEEDED(hr)) {
            IClassFactory* providerFactory = nullptr;
            const HRESULT classResult = HosacoDllGetClassObject(
                CLSID_OEMPTPROVIDER, IID_IClassFactory, reinterpret_cast<void**>(&providerFactory));
            if (classResult != CLASS_E_CLASSNOTAVAILABLE || providerFactory) hr = E_FAIL;
        }
#else
        if (SUCCEEDED(hr)) {
            IClassFactory* providerFactory = nullptr;
            const HRESULT classResult = HosacoDllGetClassObject(
                CLSID_OEMPTPROVIDER, IID_IClassFactory, reinterpret_cast<void**>(&providerFactory));
            if (FAILED(classResult) || !providerFactory) {
                hr = FAILED(classResult) ? classResult : E_FAIL;
            } else {
                const HRESULT createResult = providerFactory->CreateInstance(
                    nullptr, IID_IPrintOemPrintTicketProvider,
                    reinterpret_cast<void**>(&provider));
                if (createResult != E_NOINTERFACE || provider) hr = E_FAIL;
                providerFactory->Release();
            }
        }
#endif
        capture(12, hr);
        if (SUCCEEDED(hr)) {
            OEMDMPARAM sizeParam{};
            hr = ui->DevMode(OEMDM_SIZE, &sizeParam);
            if (SUCCEEDED(hr) && sizeParam.cbBufSize != sizeof(HOSACO_PRIVATE_DEVMODE)) hr = E_FAIL;
        }
        capture(13, hr);
        if (SUCCEEDED(hr)) {
            HOSACO_PRIVATE_DEVMODE source{};
            HOSACO_PRIVATE_DEVMODE converted{};
            SetDefaults(source);
            source.mediaWidthMm = 520;
            source.mediaLengthMm = 1234;
            source.offsetXmm = -17;
            source.mirrorWidth = 1;

            OEMDMPARAM convertParam{};
            convertParam.cbBufSize = sizeof(converted);
            convertParam.pOEMDMIn = &source;
            convertParam.pOEMDMOut = &converted;
            hr = ui->DevMode(OEMDM_CONVERT, &convertParam);
            if (SUCCEEDED(hr) && (converted.mediaWidthMm != 520 ||
                converted.mediaLengthMm != 1234 || converted.offsetXmm != -17 ||
                converted.mirrorWidth != 1)) hr = E_FAIL;
            capture(14, hr);

            HOSACO_PRIVATE_DEVMODE merged{};
            OEMDMPARAM mergeParam{};
            mergeParam.cbBufSize = sizeof(merged);
            mergeParam.pOEMDMIn = &source;
            mergeParam.pOEMDMOut = &merged;
            if (SUCCEEDED(hr)) hr = ui->DevMode(OEMDM_MERGE, &mergeParam);
            if (SUCCEEDED(hr) && (merged.mediaWidthMm != 520 ||
                merged.mediaLengthMm != 1234 || merged.offsetXmm != -17 ||
                merged.mirrorWidth != 1)) hr = E_FAIL;
            capture(15, hr);
        }
#else
        IPrintOemPrintTicketProvider* provider = nullptr;
        if (SUCCEEDED(hr)) hr = ui->QueryInterface(IID_IPrintOemPrintTicketProvider, reinterpret_cast<void**>(&provider));
        if (SUCCEEDED(hr) && provider) {
            INT* versions = nullptr;
            INT count = 0;
            hr = provider->GetSupportedVersions(nullptr, &versions, &count);
            if (SUCCEEDED(hr) && (count != 1 || !versions || versions[0] != 1)) hr = E_FAIL;
            if (versions) CoTaskMemFree(versions);

            // Mirror the spooler's namespace contract in this standalone verifier:
            // ask the provider for its URI, then declare it using a prefix owned
            // by the simulated core driver. A hard-coded provider prefix must fail.
            BSTR defaultPrivateNamespace = nullptr;
            if (SUCCEEDED(hr))
                hr = provider->QueryDeviceDefaultNamespace(&defaultPrivateNamespace);
            if (SUCCEEDED(hr) && (!defaultPrivateNamespace || SysStringLen(defaultPrivateNamespace) == 0))
                hr = E_INVALIDARG;

            INT namespaceCount = 0;
            BSTR* namespaces = nullptr;
            OEMPTOPTS bindOptions{};
            if (SUCCEEDED(hr))
                hr = provider->BindPrinter(nullptr, 1, &bindOptions, &namespaceCount, &namespaces);
            if (SUCCEEDED(hr) && (bindOptions != OEMPT_NOSNAPSHOT || namespaceCount != 1 ||
                !namespaces || !namespaces[0] ||
                _wcsicmp(namespaces[0], defaultPrivateNamespace) != 0))
                hr = E_FAIL;
            if (namespaces) {
                for (INT index = 0; index < namespaceCount; ++index)
                    if (namespaces[index]) SysFreeString(namespaces[index]);
                CoTaskMemFree(namespaces);
            }

            std::wstring privateNamespaceText;
            if (SUCCEEDED(hr))
                privateNamespaceText.assign(defaultPrivateNamespace, SysStringLen(defaultPrivateNamespace));

            IXMLDOMDocument2* ticket = nullptr;
            if (SUCCEEDED(hr)) hr = CoCreateInstance(CLSID_DOMDocument60, nullptr, CLSCTX_INPROC_SERVER,
                IID_IXMLDOMDocument2, reinterpret_cast<void**>(&ticket));
            if (SUCCEEDED(hr) && ticket) {
                const std::wstring xml =
                    L"<psf:PrintTicket "
                    L"xmlns:psf='http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework' "
                    L"xmlns:psk='http://schemas.microsoft.com/windows/2003/08/printing/printschemakeywords' "
                    L"xmlns:xsi='http://www.w3.org/2001/XMLSchema-instance' "
                    L"xmlns:xsd='http://www.w3.org/2001/XMLSchema' "
                    L"xmlns:corePrivate='" + privateNamespaceText + L"'/>";
                BSTR markup = SysAllocString(xml.c_str());
                VARIANT_BOOL loaded = VARIANT_FALSE;
                if (!markup) hr = E_OUTOFMEMORY;
                else {
                    hr = ticket->loadXML(markup, &loaded);
                    SysFreeString(markup);
                    if (SUCCEEDED(hr) && loaded != VARIANT_TRUE) hr = E_FAIL;
                }
                auto verifyMediaRoundTrip = [&](DWORD widthMm, DWORD lengthMm,
                                                     bool expectPublicLength) -> HRESULT {
                    HOSACO_PRIVATE_DEVMODE source{};
                    SetDefaults(source);
                    source.mediaWidthMm = widthMm;
                    source.mediaLengthMm = lengthMm;
                    source.marginMm = 12;
                    source.offsetXmm = -7;
                    source.offsetYmm = 31;
                    source.rotationDegrees = 90;
                    source.placementMode = 2;
                    source.materialProfile = 3;
                    source.mirrorWidth = 0;

                    DEVMODEW publicInput{};
                    publicInput.dmSize = sizeof(publicInput);
                    HRESULT result = provider->ConvertDevModeToPrintTicket(
                        sizeof(publicInput), &publicInput, sizeof(source), &source, ticket);
                    if (FAILED(result)) return result;

                    HOSACO_PRIVATE_DEVMODE converted{};
                    SetDefaults(converted);
                    DEVMODEW publicOutput{};
                    publicOutput.dmSize = sizeof(publicOutput);
                    result = provider->ConvertPrintTicketToDevMode(
                        ticket, sizeof(publicOutput), &publicOutput, sizeof(converted), &converted);
                    if (FAILED(result)) return result;

                    if (converted.mediaWidthMm != widthMm || converted.mediaLengthMm != lengthMm ||
                        converted.marginMm != 12 || converted.offsetXmm != -7 ||
                        converted.offsetYmm != 31 || converted.rotationDegrees != 90 ||
                        converted.placementMode != 2 || converted.materialProfile != 3 ||
                        converted.mirrorWidth != 0)
                        return E_FAIL;

                    const bool longRollFormExpected =
                        lengthMm > kMaximumPublicDevmodeDimensionMm;
                    if (expectPublicLength) {
                        // Normal media fits the public DEVMODE SHORT fields.
                        // Keep both axes as DMPAPER_USER values in tenths of mm.
                        if (longRollFormExpected ||
                            (publicOutput.dmFields & DM_PAPERWIDTH) == 0 ||
                            (publicOutput.dmFields & DM_PAPERLENGTH) == 0 ||
                            (publicOutput.dmFields & DM_FORMNAME) != 0 ||
                            publicOutput.dmPaperSize != DMPAPER_USER ||
                            publicOutput.dmPaperWidth != static_cast<SHORT>(widthMm * 10) ||
                            publicOutput.dmPaperLength != static_cast<SHORT>(lengthMm * 10))
                            return E_FAIL;
                    } else {
                        // Long-roll media must not overflow the signed SHORT
                        // fields. The driver deliberately represents this job
                        // through an exact, versioned named Windows form.
                        const std::wstring expectedFormName =
                            BuildLongRollFormName(widthMm, lengthMm);
                        constexpr DWORD kPublicPaperFields =
                            DM_PAPERSIZE | DM_PAPERWIDTH | DM_PAPERLENGTH;
                        if (!longRollFormExpected ||
                            (publicOutput.dmFields & DM_FORMNAME) == 0 ||
                            (publicOutput.dmFields & kPublicPaperFields) != 0 ||
                            publicOutput.dmPaperSize != 0 ||
                            publicOutput.dmPaperWidth != 0 ||
                            publicOutput.dmPaperLength != 0 ||
                            _wcsicmp(publicOutput.dmFormName, expectedFormName.c_str()) != 0)
                            return E_FAIL;
                    }
                    return S_OK;
                };

                // Both normal media and long-roll media must preserve X and Y.
                hr = verifyMediaRoundTrip(63, 100, true);
                capture(16, hr);
                if (SUCCEEDED(hr)) {
                    hr = verifyMediaRoundTrip(123, 4567, false);
                    capture(17, hr);
                }
                if (SUCCEEDED(hr)) {
                    hr = verifyMediaRoundTrip(630, 4980, false);
                    capture(18, hr);
                }
                if (ticket) ticket->Release();
            }
            if (defaultPrivateNamespace) SysFreeString(defaultPrivateNamespace);
            provider->Release();
        }
#endif
        if (ui) ui->Release();
    }
    factory->Release();
    if (uninitialize) CoUninitialize();
    return finish(99, hr);
}

#if defined(HOSACO_DIAGNOSTIC_VERIFY_STAGE)
extern "C" __declspec(dllexport) DWORD WINAPI HosacoGetVerifyFailureStage() noexcept {
    return static_cast<DWORD>(InterlockedCompareExchange(&g_verifyFailureStage, 0, 0));
}

extern "C" __declspec(dllexport) HRESULT WINAPI HosacoGetVerifyFailureHresult() noexcept {
    return static_cast<HRESULT>(InterlockedCompareExchange(&g_verifyFailureHresult, 0, 0));
}
#endif

