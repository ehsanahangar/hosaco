#ifdef _WIN32
#include "HosacoProtocol.hpp"
#include "Win32SerialTransport.hpp"
#include <iostream>
#include <string>

int wmain(int argc, wchar_t** argv) {
    const std::wstring port = argc > 1 ? argv[1] : L"COM7";
    std::wcout << L"HOSACO HC-630 40x40 mm PEN TEST on " << port << L"\n"
               << L"Remove the blade, install the pen, secure paper, and set the plotter ONLINE.\n"
               << L"Type SEND to transmit: ";
    std::wstring approval;
    std::getline(std::wcin, approval);
    if (approval != L"SEND") {
        std::wcout << L"Cancelled. Nothing sent.\n";
        return 0;
    }
    try {
        hosaco::sendToSerialPort(port, hosaco::makeSquareTest());
        std::wcout << L"Command sent successfully.\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "ERROR: " << e.what() << "\n";
        return 1;
    }
}
#else
int main() { return 0; }
#endif
