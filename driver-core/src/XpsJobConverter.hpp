#pragma once
#include "XpsGeometry.hpp"
#include "HosacoProtocol.hpp"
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
    hosaco::OriginMode originMode{hosaco::OriginMode::CurrentHeadRelative};
};

// Applies a parsed Document/Page PrintTicket as an overlay on inherited job
// settings. A reader may mutate several fields before discovering malformed
// data; commit only when it reports a complete, successful parse.
template <typename Reader>
bool applyPageOptionsAtomically(PageOptions& inherited, Reader&& reader) {
    PageOptions candidate = inherited;
    if (!reader(candidate)) return false;
    inherited = candidate;
    return true;
}

// Converts flattened FixedPage coordinates (96-DPI DIPs) to one HC-630 page job.
// X is roll width; Y is feed length. By default, page (0,0) is the operator-set
// current head position at the start of the job; no absolute home/return is commanded.
std::string buildPageJob(const std::vector<Figure>& figures,
                         double pageWidthDip,
                         double pageHeightDip,
                         const PageOptions& options = {});

} // namespace hosaco::xps
