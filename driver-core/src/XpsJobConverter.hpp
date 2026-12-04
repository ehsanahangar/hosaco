#pragma once
#include "XpsGeometry.hpp"
#include <string>
#include <vector>

namespace hosaco::xps {

struct PageOptions {
    double unitsPerMm{40.0};
    double mediaWidthMm{630.0};
    double mediaLengthMm{1000.0};
    double marginMm{0.0};
    double offsetXmm{0.0};
    double offsetYmm{0.0};
    double maxDeviceWidthMm{630.0};
    double maxPageLengthMm{5000.0};
    unsigned rotationDegrees{0}; // rotate artwork within the selected roll media
    unsigned placementMode{0};   // 0=start edge, 1=center, 2=fit to sheet
    bool mirrorWidth{false};
};

// Converts flattened FixedPage coordinates (96-DPI DIPs) to one HC-630 page job.
// X is roll width; Y is feed length. The default origin is the media/head-stop edge.
std::string buildPageJob(const std::vector<Figure>& figures,
                         double pageWidthDip,
                         double pageHeightDip,
                         const PageOptions& options = {});

} // namespace hosaco::xps
