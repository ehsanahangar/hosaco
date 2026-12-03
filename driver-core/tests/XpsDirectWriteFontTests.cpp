#include "XpsDirectWriteFont.hpp"

#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
}

int main(int argc, char** argv) {
    try {
        if (argc != 2) {
            std::cerr << "Usage: XpsDirectWriteFontTests <path-to-ttf-or-otf>\n";
            return 2;
        }

        std::ifstream input(argv[1], std::ios::binary);
        if (!input) throw std::runtime_error("Could not open the Windows test font.");
        std::vector<std::uint8_t> fontBytes(
            std::istreambuf_iterator<char>(input),
            std::istreambuf_iterator<char>());
        require(!fontBytes.empty(), "The test font file is empty.");

        hosaco::xps::XpsDirectWriteFont font;
        const std::vector<std::uint8_t> malformed{0x00, 0x01, 0x02, 0x03};
        require(FAILED(font.create(malformed, 0)),
                "Malformed in-memory font data must be rejected.");
        require(font.get() == nullptr,
                "A rejected font must not leave a partially created font face.");

        const HRESULT hr = font.create(fontBytes, 0);
        if (FAILED(hr)) {
            std::cerr << "DirectWrite memory-font load failed: 0x"
                      << std::hex << static_cast<unsigned long>(hr) << "\n";
            return 1;
        }

        require(font.get() != nullptr, "DirectWrite did not return a font face.");
        require(font.glyphCount() > 0, "The loaded font face has no glyphs.");

        font.reset();
        require(font.get() == nullptr && font.glyphCount() == 0,
                "Reset must release the face, file and registered loader.");

        const HRESULT reloadHr = font.create(fontBytes, 0);
        require(SUCCEEDED(reloadHr),
                "The custom loader must be registerable again after reset.");
        require(font.glyphCount() > 0,
                "Reloading through a fresh in-memory loader must produce glyphs.");

        std::cout << "PASS: DirectWrite loaded a font from memory without a temporary font file; "
                     "malformed bytes were rejected and loader reset/re-registration succeeded.\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << "\n";
        return 1;
    }
}
