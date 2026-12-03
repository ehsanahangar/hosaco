#pragma once
#include "XpsGeometry.hpp"
#include <string>
#include <vector>

namespace hosaco::xps {

struct PageOptions {
    double unitsPerMm{40.0};
    double marginMm{10.0};
    double maxDeviceWidthMm{630.0};
    double maxPageLengthMm{5000.0};
    // Print Schema PageMirrorImage=MirrorImageWidth. Disabled by default.
    bool mirrorWidth{false};
};

// Converts flattened FixedPage coordinates (96-DPI DIPs) to one HC-630 page job.
// The output format is based on the physically verified 40x40mm pen test.
std::string buildPageJob(const std::vector<Figure>& figures,
                         double pageWidthDip,
                         double pageHeightDip,
                         const PageOptions& options = {});

} // namespace hosaco::xps
