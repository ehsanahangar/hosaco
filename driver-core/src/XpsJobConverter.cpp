#include "XpsJobConverter.hpp"
#include "HosacoProtocol.hpp"
#include <cmath>
#include <stdexcept>

namespace hosaco::xps {
namespace {
constexpr double kDipToMm = 25.4 / 96.0;
}

std::string buildPageJob(const std::vector<Figure>& figures,
                         double pageWidthDip,
                         double pageHeightDip,
                         const PageOptions& options) {
    if (!std::isfinite(pageWidthDip) || !std::isfinite(pageHeightDip) ||
        pageWidthDip <= 0.0 || pageHeightDip <= 0.0)
        throw std::invalid_argument("FixedPage dimensions must be finite and positive");
    if (!std::isfinite(options.unitsPerMm) || options.unitsPerMm <= 0.0 ||
        !std::isfinite(options.marginMm) || options.marginMm < 0.0 ||
        !std::isfinite(options.maxDeviceWidthMm) || options.maxDeviceWidthMm <= 0.0 ||
        !std::isfinite(options.maxPageLengthMm) || options.maxPageLengthMm <= 0.0)
        throw std::invalid_argument("Invalid HOSACO page options");

    const double pageWidthMm = pageWidthDip * kDipToMm;
    const double pageHeightMm = pageHeightDip * kDipToMm;
    if (pageWidthMm + 2.0 * options.marginMm > options.maxDeviceWidthMm ||
        pageHeightMm + 2.0 * options.marginMm > options.maxPageLengthMm)
        throw std::out_of_range("XPS page plus margins exceeds configured HC-630 media limits");

    auto clipped = clipFigures(figures, 0.0, 0.0, pageWidthDip, pageHeightDip);
    if (options.mirrorWidth) {
        // Print Schema MirrorImageWidth reflects the page about its vertical centerline.
        for (auto& figure : clipped) {
            for (auto& point : figure.points) point.x = pageWidthDip - point.x;
        }
    }
    hosaco::JobBuilder job(options.unitsPerMm);
    job.begin();
    size_t runCount = 0;
    for (const auto& figure : clipped) {
        if (figure.points.size() < 2) continue;
        const Point first = figure.points.front();
        job.moveTo({options.marginMm + first.x * kDipToMm,
                    options.marginMm + first.y * kDipToMm});
        for (size_t i = 1; i < figure.points.size(); ++i) {
            const Point point = figure.points[i];
            job.lineTo({options.marginMm + point.x * kDipToMm,
                        options.marginMm + point.y * kDipToMm});
        }
        ++runCount;
    }
    if (!runCount) throw std::runtime_error("XPS page contains no supported vector paths");
    job.end();
    return job.command();
}

} // namespace hosaco::xps
