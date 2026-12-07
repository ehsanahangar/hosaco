#ifdef _WIN32
#include "Win32SerialTransport.hpp"
#include <windows.h>
#include <stdexcept>
#include <string>

namespace hosaco {
namespace {
class UniqueHandle {
public:
    explicit UniqueHandle(HANDLE h) : h_(h) {}
    ~UniqueHandle() { if (h_ != INVALID_HANDLE_VALUE && h_ != nullptr) CloseHandle(h_); }
    HANDLE get() const { return h_; }
    UniqueHandle(const UniqueHandle&) = delete;
    UniqueHandle& operator=(const UniqueHandle&) = delete;
private:
    HANDLE h_;
};

[[noreturn]] void winError(const char* action) {
    const DWORD e = GetLastError();
    throw std::runtime_error(std::string(action) + " failed; Win32 error=" + std::to_string(e));
}
}

void sendToSerialPort(const std::wstring& portName, const std::string& bytes) {
    if (bytes.empty()) throw std::invalid_argument("No plotter data to send");
    std::wstring device = portName;
    if (device.rfind(L"\\\\.\\", 0) != 0) device = L"\\\\.\\" + device;

    UniqueHandle port(CreateFileW(device.c_str(), GENERIC_READ | GENERIC_WRITE, 0,
        nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
    if (port.get() == INVALID_HANDLE_VALUE) winError("CreateFile(COM)");

    if (!SetupComm(port.get(), 4096, 4096)) winError("SetupComm");

    DCB dcb{};
    dcb.DCBlength = sizeof(dcb);
    if (!GetCommState(port.get(), &dcb)) winError("GetCommState");
    dcb.BaudRate = CBR_9600;
    dcb.ByteSize = 8;
    dcb.Parity = NOPARITY;
    dcb.StopBits = ONESTOPBIT;
    dcb.fBinary = TRUE;
    dcb.fParity = FALSE;
    dcb.fOutxCtsFlow = FALSE;
    dcb.fOutxDsrFlow = FALSE;
    dcb.fDtrControl = DTR_CONTROL_DISABLE;
    dcb.fDsrSensitivity = FALSE;
    dcb.fTXContinueOnXoff = TRUE;
    dcb.fOutX = TRUE;
    dcb.fInX = TRUE;
    dcb.fErrorChar = FALSE;
    dcb.fNull = FALSE;
    dcb.fRtsControl = RTS_CONTROL_DISABLE;
    dcb.fAbortOnError = FALSE;
    if (!SetCommState(port.get(), &dcb)) winError("SetCommState");

    COMMTIMEOUTS timeouts{};
    timeouts.ReadIntervalTimeout = MAXDWORD;
    timeouts.ReadTotalTimeoutMultiplier = 0;
    timeouts.ReadTotalTimeoutConstant = 0;
    timeouts.WriteTotalTimeoutMultiplier = 10;
    timeouts.WriteTotalTimeoutConstant = 5000;
    if (!SetCommTimeouts(port.get(), &timeouts)) winError("SetCommTimeouts");

    PurgeComm(port.get(), PURGE_RXCLEAR | PURGE_TXCLEAR);
    size_t offset = 0;
    while (offset < bytes.size()) {
        DWORD written = 0;
        const DWORD chunk = static_cast<DWORD>((bytes.size() - offset) > 0x7fffffff
            ? 0x7fffffff : (bytes.size() - offset));
        if (!WriteFile(port.get(), bytes.data() + offset, chunk, &written, nullptr))
            winError("WriteFile(COM)");
        if (written == 0) throw std::runtime_error("Serial write returned zero bytes");
        offset += written;
    }
    if (!FlushFileBuffers(port.get())) winError("FlushFileBuffers");
}
}
#endif
