#include "XpsGeometry.hpp"
#include "XpsJobConverter.hpp"
#include <iostream>
#include <stdexcept>
#include <string>

namespace {
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}

std::string render(const char* path, double widthMm, double lengthMm) {
    hosaco::xps::PageOptions options;
    options.mediaWidthMm = widthMm;
    options.mediaLengthMm = lengthMm;
    const double pageWidthDip = widthMm * 96.0 / 25.4;
    const double pageHeightDip = lengthMm * 96.0 / 25.4;
    return hosaco::xps::buildPageJob(
        hosaco::xps::parsePathData(path), pageWidthDip, pageHeightDip, options);
}
}

int main() {
    try {
        // Deliberately asymmetric media proves that X is physical width and Y is
        // feed length. The source crosses both far edges, so renderer clipping
        // must preserve 300 mm on X and 400 mm on Y independently.
        const std::string custom = render(
            "M0,0 L1511.811023622,0 M0,0 L0,1889.763779528", 300.0, 400.0);
        require(custom ==
            "\r\n;PR;PU;PU0,0;PD12000,0;PU-12000,0;PD0,16000;PU;!PG;",
            "CUSTOM300X400 was not preserved as X=300 mm and Y=400 mm at the renderer boundary");

        // The same geometry on the default 63 x 100 mm media must produce a
        // different command stream. This catches silent fallback to defaults.
        const std::string defaults = render(
            "M0,0 L1511.811023622,0 M0,0 L0,1889.763779528", 63.0, 100.0);
        require(defaults ==
            "\r\n;PR;PU;PU0,0;PD2520,0;PU-2520,0;PD0,4000;PU;!PG;",
            "Default 63x100 renderer boundary did not preserve X/Y dimensions");
        require(custom != defaults,
            "Custom and default media generated identical PDL; media dimensions were ignored");

        std::cout << "MEDIA_PIPELINE custom_mm=300x400 custom_units=12000x16000 "
                     "default_mm=63x100 default_units=2520x4000 axes=X:width,Y:feed\n";
        std::cout << "PASS: asymmetric custom media reaches renderer clipping and PDL coordinates.\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << "\n";
        return 1;
    }
}
