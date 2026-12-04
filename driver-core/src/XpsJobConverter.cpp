#include "XpsJobConverter.hpp"
#include "HosacoProtocol.hpp"
#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace hosaco::xps {
namespace {
constexpr double kDipToMm = 25.4 / 96.0;

void rotateFigures90(std::vector<Figure>& figures, double pageHeightDip) {
    for (auto& figure : figures) {
        for (auto& point : figure.points) {
            const double oldX = point.x;
            point.x = pageHeightDip - point.y;
            point.y = oldX;
        }
    }
}
}

std::string buildPageJob(const std::vector<Figure>& figures,
                         double pageWidthDip,
                         double pageHeightDip,
                         const PageOptions& options) {
    if (!std::isfinite(pageWidthDip) || !std::isfinite(pageHeightDip) ||
        pageWidthDip <= 0.0 || pageHeightDip <= 0.0)
        throw std::invalid_argument("FixedPage dimensions must be finite and positive");

    const double values[] = {
        options.unitsPerMm, options.mediaWidthMm, options.mediaLengthMm, options.marginMm,
        options.offsetXmm, options.offsetYmm, options.maxDeviceWidthMm, options.maxPageLengthMm
    };
    for (double value : values) if (!std::isfinite(value))
        throw std::invalid_argument("HOSACO page settings must be finite");

    if (options.unitsPerMm <= 0.0 ||
        options.mediaWidthMm < 30.0 || options.mediaWidthMm > options.maxDeviceWidthMm ||
        options.mediaLengthMm < 30.0 || options.mediaLengthMm > options.maxPageLengthMm ||
        options.marginMm < 0.0 || options.marginMm > 100.0 ||
        options.offsetXmm < -1000.0 || options.offsetXmm > 1000.0 ||
        options.offsetYmm < -1000.0 || options.offsetYmm > 1000.0 ||
        (options.rotationDegrees != 0 && options.rotationDegrees != 90) ||
        options.placementMode > 2)
        throw std::out_of_range("HOSACO media, origin, rotation or placement settings are outside supported bounds");

    const double printableWidthMm = options.mediaWidthMm - 2.0 * options.marginMm;
    const double printableLengthMm = options.mediaLengthMm - 2.0 * options.marginMm;
    if (printableWidthMm <= 0.0 || printableLengthMm <= 0.0)
        throw std::out_of_range("HOSACO safety margin leaves no printable media area");

    std::vector<Figure> transformed = figures;
    double orientedWidthDip = pageWidthDip;
    double orientedHeightDip = pageHeightDip;
    if (options.rotationDegrees == 90) {
        rotateFigures90(transformed, pageHeightDip);
        orientedWidthDip = pageHeightDip;
        orientedHeightDip = pageWidthDip;
    }

    const double orientedWidthMm = orientedWidthDip * kDipToMm;
    const double orientedHeightMm = orientedHeightDip * kDipToMm;
    double scale = 1.0;
    if (options.placementMode == 2) {
        scale = std::min(printableWidthMm / orientedWidthMm,
                         printableLengthMm / orientedHeightMm);
        if (!std::isfinite(scale) || scale <= 0.0)
            throw std::out_of_range("Could not fit the artwork into the selected HC-630 media");
    }

    double originXmm = options.marginMm + options.offsetXmm;
    double originYmm = options.marginMm + options.offsetYmm;
    if (options.placementMode == 1 || options.placementMode == 2) {
        originXmm += (printableWidthMm - orientedWidthMm * scale) / 2.0;
        originYmm += (printableLengthMm - orientedHeightMm * scale) / 2.0;
    }

    // Transform into physical sheet millimetres first; clipping is then performed
    // against the actual selected roll dimensions, not the source document page.
    for (auto& figure : transformed) {
        for (auto& point : figure.points) {
            point.x = originXmm + point.x * kDipToMm * scale;
            point.y = originYmm + point.y * kDipToMm * scale;
        }
    }

    auto clipped = clipFigures(transformed,
        options.marginMm, options.marginMm,
        options.mediaWidthMm - options.marginMm,
        options.mediaLengthMm - options.marginMm);

    if (options.mirrorWidth) {
        // Reflection is around the physical roll-width axis after origin/placement.
        for (auto& figure : clipped) {
            for (auto& point : figure.points) point.x = options.mediaWidthMm - point.x;
        }
    }

    hosaco::JobBuilder job(options.unitsPerMm);
    job.begin();
    size_t runCount = 0;
    for (const auto& figure : clipped) {
        if (figure.points.size() < 2) continue;
        const Point first = figure.points.front();
        job.moveTo({first.x, first.y});
        for (size_t i = 1; i < figure.points.size(); ++i) {
            const Point point = figure.points[i];
            job.lineTo({point.x, point.y});
        }
        ++runCount;
    }
    if (!runCount) throw std::runtime_error("XPS page contains no supported vector paths inside the selected media bounds");
    job.end();
    return job.command();
}

} // namespace hosaco::xps
