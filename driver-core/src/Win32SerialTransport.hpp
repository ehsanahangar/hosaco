#pragma once
#ifdef _WIN32
#include <string>
namespace hosaco {
void sendToSerialPort(const std::wstring& portName, const std::string& bytes);
}
#endif
