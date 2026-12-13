#include "XpsJobConverter.hpp"
#include "HosacoProtocol.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <stdexcept>
#include <cstdint>
#include <unordered_set>
#include <map>
#include <numeric>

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

struct DevicePoint {
    std::int64_t x{};
    std::int64_t y{};

    bool operator==(const DevicePoint& other) const noexcept {
        return x == other.x && y == other.y;
    }
};

struct SegmentKey {
    DevicePoint first;
    DevicePoint second;

    bool operator==(const SegmentKey& other) const noexcept {
        return first == other.first && second == other.second;
    }
};

struct SegmentKeyHash {
    std::size_t operator()(const SegmentKey& key) const noexcept {
        std::size_t seed = std::hash<std::int64_t>{}(key.first.x);
        const auto combine = [&seed](std::int64_t value) {
            seed ^= std::hash<std::int64_t>{}(value) + std::size_t{0x9e3779b9} +
                    (seed << 6) + (seed >> 2);
        };
        combine(key.first.y);
        combine(key.second.x);
        combine(key.second.y);
        return seed;
    }
};

// Canonical integer representation of a supporting line. Using a primitive
// direction and a line invariant lets the converter split a long edge at
// endpoints introduced by other XPS paths, even when one exporter writes
// A->D and another writes A->B->C->D.
struct SupportingLine {
    std::int64_t dx{};
    std::int64_t dy{};
    std::int64_t offset{};

    bool operator<(const SupportingLine& other) const noexcept {
        if (dx != other.dx) return dx < other.dx;
        if (dy != other.dy) return dy < other.dy;
        return offset < other.offset;
    }
};

SupportingLine makeSupportingLine(DevicePoint from, DevicePoint to) {
    const std::int64_t rawDx = to.x - from.x;
    const std::int64_t rawDy = to.y - from.y;
    const auto magnitude = [](std::int64_t value) { return value < 0 ? -value : value; };
    const std::int64_t divisor = std::gcd(magnitude(rawDx), magnitude(rawDy));
    if (divisor == 0) return {};

    std::int64_t dx = rawDx / divisor;
    std::int64_t dy = rawDy / divisor;
    if (dx < 0 || (dx == 0 && dy < 0)) {
        dx = -dx;
        dy = -dy;
    }
    return {dx, dy, dx * from.y - dy * from.x};
}

std::int64_t lineParameter(DevicePoint point, const SupportingLine& line) noexcept {
    return line.dx * point.x + line.dy * point.y;
}

DevicePoint toDevicePoint(Point point, double unitsPerMm) {
    return {
        static_cast<std::int64_t>(std::llround(point.x * unitsPerMm)),
        static_cast<std::int64_t>(std::llround(point.y * unitsPerMm))
    };
}

SegmentKey makeUndirectedSegmentKey(Point from, Point to, double unitsPerMm) {
    DevicePoint first = toDevicePoint(from, unitsPerMm);
    DevicePoint second = toDevicePoint(to, unitsPerMm);
    if (second.x < first.x || (second.x == first.x && second.y < first.y))
        std::swap(first, second);
    return {first, second};
}

double distanceUnits(DevicePoint a, DevicePoint b) noexcept {
    const double dx = static_cast<double>(b.x - a.x);
    const double dy = static_cast<double>(b.y - a.y);
    return std::sqrt(dx * dx + dy * dy);
}

double parallelError(DevicePoint a, DevicePoint b) noexcept {
    const double ax = static_cast<double>(a.x);
    const double ay = static_cast<double>(a.y);
    const double bx = static_cast<double>(b.x);
    const double by = static_cast<double>(b.y);
    const double denominator = std::sqrt((ax * ax + ay * ay) * (bx * bx + by * by));
    return denominator <= 0.0 ? 1.0 : std::abs(ax * by - ay * bx) / denominator;
}

double perpendicularError(DevicePoint a, DevicePoint b) noexcept {
    const double ax = static_cast<double>(a.x);
    const double ay = static_cast<double>(a.y);
    const double bx = static_cast<double>(b.x);
    const double by = static_cast<double>(b.y);
    const double denominator = std::sqrt((ax * ax + ay * ay) * (bx * bx + by * by));
    return denominator <= 0.0 ? 1.0 : std::abs(ax * bx + ay * by) / denominator;
}

bool makeFilledOutlineCenterline(
    const Figure& source, double unitsPerMm, Figure& centerline) {
    // Only closed, four-sided, fill-only paths may qualify. Ordinary XPS
    // Stroke paths, circles, compound shapes, and normal rectangles never do.
    if (!source.filledOnly || source.points.size() != 5 ||
        !std::isfinite(unitsPerMm) || unitsPerMm <= 0.0)
        return false;

    std::array<DevicePoint, 5> points{};
    for (std::size_t i = 0; i < points.size(); ++i)
        points[i] = toDevicePoint(source.points[i], unitsPerMm);
    if (!(points.front() == points.back()))
        return false;

    std::array<DevicePoint, 4> edges{};
    std::array<double, 4> lengths{};
    for (std::size_t i = 0; i < 4; ++i) {
        edges[i] = {points[i + 1].x - points[i].x,
                    points[i + 1].y - points[i].y};
        lengths[i] = distanceUnits(points[i], points[i + 1]);
        if (lengths[i] <= 0.0) return false;
    }

    const double width02 = (lengths[0] + lengths[2]) * 0.5;
    const double width13 = (lengths[1] + lengths[3]) * 0.5;
    const bool shortEdgesAre02 = width02 <= width13;
    const std::size_t shortA = shortEdgesAre02 ? 0u : 1u;
    const std::size_t shortB = shortEdgesAre02 ? 2u : 3u;
    const std::size_t longA = shortEdgesAre02 ? 1u : 0u;
    const std::size_t longB = shortEdgesAre02 ? 3u : 2u;
    const double shortWidth = shortEdgesAre02 ? width02 : width13;
    const double longLength = shortEdgesAre02 ? width13 : width02;

    // WidenPath/FillPath from a normal hairline or a narrow geometric pen
    // produces approximately 8-20 controller units of width. Keep the
    // threshold deliberately narrow (0.20-0.50 mm at 40 units/mm) and require
    // a clearly elongated strip so normal filled shapes are left intact.
    if (shortWidth < 8.0 || shortWidth > 20.0 ||
        longLength < 100.0 || longLength / shortWidth < 10.0)
        return false;

    const auto similarLength = [](double first, double second, double relativeTolerance) {
        const double scale = (std::max)(first, second);
        return scale > 0.0 && std::abs(first - second) <= scale * relativeTolerance;
    };
    if (!similarLength(lengths[shortA], lengths[shortB], 0.25) ||
        !similarLength(lengths[longA], lengths[longB], 0.15) ||
        parallelError(edges[shortA], edges[shortB]) > 0.12 ||
        parallelError(edges[longA], edges[longB]) > 0.12 ||
        perpendicularError(edges[shortA], edges[longA]) > 0.15)
        return false;

    const auto midpoint = [](DevicePoint first, DevicePoint second) {
        return Point{
            (static_cast<double>(first.x) + static_cast<double>(second.x)) * 0.5,
            (static_cast<double>(first.y) + static_cast<double>(second.y)) * 0.5
        };
    };

    // Join the midpoints of the two short end caps. This emits one physical
    // centerline for an expanded stroke instead of plotting both boundaries.
    Point start{}, end{};
    if (shortEdgesAre02) {
        start = midpoint(points[0], points[1]);
        end = midpoint(points[2], points[3]);
    } else {
        start = midpoint(points[1], points[2]);
        end = midpoint(points[3], points[4]);
    }

    centerline = Figure{};
    centerline.points = {
        Point{start.x / unitsPerMm, start.y / unitsPerMm},
        Point{end.x / unitsPerMm, end.y / unitsPerMm}
    };
    return true;
}

std::vector<Figure> normalizeFilledOutlineStrips(
    const std::vector<Figure>& figures, double unitsPerMm) {
    std::vector<Figure> normalized;
    normalized.reserve(figures.size());
    for (const auto& figure : figures) {
        Figure centerline;
        if (makeFilledOutlineCenterline(figure, unitsPerMm, centerline))
            normalized.push_back(std::move(centerline));
        else
            normalized.push_back(figure);
    }
    return normalized;
}

std::vector<Figure> removeDuplicateDeviceSegments(
    const std::vector<Figure>& figures, double unitsPerMm) {
    // Plotter coordinates are integer device units. First collect every vertex
    // on each supporting line, so a full edge A->D and the same edge emitted as
    // A->B->C->D can be compared as the same atomic segments.
    std::map<SupportingLine, std::map<std::int64_t, Point>> lineBreakpoints;
    for (const auto& figure : figures) {
        if (figure.points.size() < 2) continue;
        for (std::size_t i = 1; i < figure.points.size(); ++i) {
            const Point from = figure.points[i - 1];
            const Point to = figure.points[i];
            const DevicePoint fromDevice = toDevicePoint(from, unitsPerMm);
            const DevicePoint toDevice = toDevicePoint(to, unitsPerMm);
            if (fromDevice == toDevice) continue;

            const auto line = makeSupportingLine(fromDevice, toDevice);
            auto& breakpoints = lineBreakpoints[line];
            breakpoints.try_emplace(lineParameter(fromDevice, line), from);
            breakpoints.try_emplace(lineParameter(toDevice, line), to);
        }
    }

    std::unordered_set<SegmentKey, SegmentKeyHash> seen;
    std::vector<Figure> result;
    for (const auto& figure : figures) {
        if (figure.points.size() < 2) continue;
        Figure run;
        auto flushRun = [&]() {
            if (run.points.size() > 1)
                result.push_back(std::move(run));
            run = Figure{};
        };

        for (std::size_t i = 1; i < figure.points.size(); ++i) {
            const Point from = figure.points[i - 1];
            const Point to = figure.points[i];
            const DevicePoint fromDevice = toDevicePoint(from, unitsPerMm);
            const DevicePoint toDevice = toDevicePoint(to, unitsPerMm);
            if (fromDevice == toDevice) continue;

            const auto line = makeSupportingLine(fromDevice, toDevice);
            const auto& breakpoints = lineBreakpoints.at(line);
            const std::int64_t fromParameter = lineParameter(fromDevice, line);
            const std::int64_t toParameter = lineParameter(toDevice, line);
            const std::int64_t low = (std::min)(fromParameter, toParameter);
            const std::int64_t high = (std::max)(fromParameter, toParameter);

            std::vector<std::pair<std::int64_t, Point>> pieces;
            for (auto it = breakpoints.lower_bound(low);
                 it != breakpoints.end() && it->first <= high; ++it) {
                pieces.push_back(*it);
            }
            if (fromParameter > toParameter)
                std::reverse(pieces.begin(), pieces.end());

            for (std::size_t piece = 1; piece < pieces.size(); ++piece) {
                const Point pieceFrom = pieces[piece - 1].second;
                const Point pieceTo = pieces[piece].second;
                const DevicePoint pieceFromDevice = toDevicePoint(pieceFrom, unitsPerMm);
                const DevicePoint pieceToDevice = toDevicePoint(pieceTo, unitsPerMm);
                if (pieceFromDevice == pieceToDevice) continue;

                const SegmentKey key = makeUndirectedSegmentKey(pieceFrom, pieceTo, unitsPerMm);
                if (!seen.insert(key).second) {
                    // A retraced atomic part is suppressed. Break the route here
                    // so no artificial pen-down connector bridges the omitted span.
                    flushRun();
                    continue;
                }

                if (run.points.empty()) {
                    run.points.push_back(pieceFrom);
                    run.points.push_back(pieceTo);
                } else if (toDevicePoint(run.points.back(), unitsPerMm) == pieceFromDevice) {
                    run.points.push_back(pieceTo);
                } else {
                    flushRun();
                    run.points.push_back(pieceFrom);
                    run.points.push_back(pieceTo);
                }
            }
        }
        flushRun();
    }
    return result;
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
        options.placementMode > 2 ||
        (options.originMode != hosaco::OriginMode::AbsoluteMedia &&
         options.originMode != hosaco::OriginMode::CurrentHeadRelative))
        throw std::out_of_range("HOSACO media, origin, rotation or placement settings are outside supported bounds");

    const double printableWidthMm = options.mediaWidthMm - 2.0 * options.marginMm;
    const double printableLengthMm = options.mediaLengthMm - 2.0 * options.marginMm;
    if (printableWidthMm <= 0.0 || printableLengthMm <= 0.0)
        throw std::out_of_range("HOSACO safety margin leaves no printable media area");

    // A genuinely blank FixedPage is a successful no-op. It must not move
    // the plotter or emit a pen/page command. Non-empty geometry that clips
    // completely outside the requested media remains an explicit error.
    if (figures.empty()) return {};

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

    // GDI WidenPath/FillPath may turn a single narrow line into a filled,
    // closed four-sided outline. Convert only fill-only elongated quads in the
    // measured 0.20-0.50 mm width range to their centerline; normal Stroke paths,
    // circles, and regular filled rectangles remain unchanged.
    clipped = normalizeFilledOutlineStrips(clipped, options.unitsPerMm);

    // Some XPS exporters serialize the same vector edge more than once in
    // separate Path elements. Plotter strokes are physical passes, so an exact
    // retrace would cut/mark that edge twice. Suppress only segments that land
    // on identical integer HC-630 coordinates; partial and near-overlaps remain.
    clipped = removeDuplicateDeviceSegments(clipped, options.unitsPerMm);

    hosaco::JobBuilder job(options.unitsPerMm, options.originMode);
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
