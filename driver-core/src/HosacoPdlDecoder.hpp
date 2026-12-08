#pragma once

#include "HosacoProtocol.hpp"
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace hosaco {

struct PreviewSegment {
    PointMm from{};
    PointMm to{};
    bool penDown = false;
    std::size_t commandIndex = 0;
};

struct PreviewBounds {
    double minX = 0.0;
    double minY = 0.0;
    double maxX = 0.0;
    double maxY = 0.0;
    bool valid = false;
};

struct PdlPreview {
    std::vector<PreviewSegment> segments;
    PreviewBounds bounds;
    std::vector<std::string> warnings;
    bool relativeCoordinates = false;
    bool completed = false;
};

// Decodes the safe geometry subset emitted by JobBuilder (IN, PA, PR, PU, PD,
// !PG). Unknown commands are reported and ignored; this function never sends
// data to a device.
PdlPreview decodePdlPreview(const std::string& pdl, double unitsPerMm = 40.0);

} // namespace hosaco
