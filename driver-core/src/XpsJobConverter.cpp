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
    // WidenPath/FillPath can encode a thin stroked polyline as a fill-only
    // outline. XPS Fill implicitly closes an open PathFigure even when
    // IsClosed=false, so include that closing edge for this narrow-outline
    // classification only. Normal figures remain unchanged unless they pass
    // every strip-width, aspect-ratio, parallel-side and bevel-join check.
    if (!source.filledOnly || source.points.size() < 4 ||
        source.points.size() > 9 || !std::isfinite(unitsPerMm) ||
        unitsPerMm <= 0.0)
        return false;

    std::vector<Point> filledBoundary = source.points;
    const DevicePoint firstPoint = toDevicePoint(filledBoundary.front(), unitsPerMm);
    const DevicePoint lastPoint = toDevicePoint(filledBoundary.back(), unitsPerMm);
    if (!(firstPoint == lastPoint))
        filledBoundary.push_back(filledBoundary.front());
    if (filledBoundary.size() < 5 || filledBoundary.size() > 9 ||
        ((filledBoundary.size() - 1) % 2) != 0)
        return false;

    const std::size_t vertexCount = filledBoundary.size() - 1;
    const std::size_t sideSegments = vertexCount / 2;
    std::array<DevicePoint, 8> vertices{};
    std::array<DevicePoint, 8> edges{};
    std::array<double, 8> lengths{};
    for (std::size_t i = 0; i < vertexCount; ++i)
        vertices[i] = toDevicePoint(filledBoundary[i], unitsPerMm);
    if (!(vertices.front() == toDevicePoint(filledBoundary.back(), unitsPerMm)))
        return false;

    for (std::size_t i = 0; i < vertexCount; ++i) {
        const auto& from = vertices[i];
        const auto& to = vertices[(i + 1) % vertexCount];
        edges[i] = {to.x - from.x, to.y - from.y};
        lengths[i] = distanceUnits(from, to);
        if (lengths[i] <= 0.0) return false;
    }

    const auto similarLength = [](double first, double second, double relativeTolerance) {
        const double scale = (std::max)(first, second);
        return scale > 0.0 && std::abs(first - second) <= scale * relativeTolerance;
    };
    const auto midpoint = [](DevicePoint first, DevicePoint second) {
        return Point{
            (static_cast<double>(first.x) + static_cast<double>(second.x)) * 0.5,
            (static_cast<double>(first.y) + static_cast<double>(second.y)) * 0.5
        };
    };

    // In a widened line outline, the two short opposite end caps represent
    // the stroke width. The two side chains have matching segment structure
    // and run in opposite polygon directions. Pair their corresponding
    // vertices and take the midpoint to reconstruct the original centerline.
    for (std::size_t capA = 0; capA < vertexCount; ++capA) {
        const std::size_t capB = (capA + sideSegments) % vertexCount;
        const double capWidth = (lengths[capA] + lengths[capB]) * 0.5;
        if (capWidth < 8.0 || capWidth > 20.0 ||
            !similarLength(lengths[capA], lengths[capB], 0.25) ||
            parallelError(edges[capA], edges[capB]) > 0.12)
            continue;

        double sideLengthA = 0.0;
        double sideLengthB = 0.0;
        bool matchingSides = true;
        for (std::size_t k = 0; k + 1 < sideSegments; ++k) {
            const std::size_t edgeA = (capA + 1 + k) % vertexCount;
            const std::size_t edgeB = (capA + vertexCount - 1 - k) % vertexCount;
            const DevicePoint reversedB{-edges[edgeB].x, -edges[edgeB].y};
            sideLengthA += lengths[edgeA];
            sideLengthB += lengths[edgeB];
            if (!similarLength(lengths[edgeA], lengths[edgeB], 0.25) ||
                parallelError(edges[edgeA], reversedB) > 0.12 ||
                // MXDC rounds opposing bevel edges independently. The user's
                // captured FreeHand diagonal strip misses the old 0.15 cosine
                // tolerance by 0.006; 0.20 still requires a near-right-angle cap.
                perpendicularError(edges[capA], edges[edgeA]) > 0.20 ||
                perpendicularError(edges[capB], edges[edgeB]) > 0.20) {
                matchingSides = false;
                break;
            }
        }
        if (!matchingSides ||
            sideLengthA < 100.0 ||
            sideLengthA / capWidth < 10.0 ||
            !similarLength(sideLengthA, sideLengthB, 0.15))
            continue;

        centerline = Figure{};
        centerline.points.reserve(sideSegments);
        centerline.points.push_back(midpoint(
            vertices[capA], vertices[(capA + 1) % vertexCount]));

        // Interior centerline vertices correspond to the two widened sides.
        // A four-sided rectangle has no interior vertices; a six-sided
        // bevelled polyline has one, and an eight-sided polyline has two.
        for (std::size_t k = 0; k + 2 < sideSegments; ++k) {
            const std::size_t sidePointA = (capA + 2 + k) % vertexCount;
            const std::size_t sidePointB = (capA + vertexCount - 1 - k) % vertexCount;
            centerline.points.push_back(midpoint(vertices[sidePointA], vertices[sidePointB]));
        }

        centerline.points.push_back(midpoint(
            vertices[capB], vertices[(capB + 1) % vertexCount]));
        for (auto& point : centerline.points) {
            point.x /= unitsPerMm;
            point.y /= unitsPerMm;
        }
        return centerline.points.size() >= 2;
    }
    return false;
}

bool isSmallFilledJoinPatch(
    const Figure& source, const std::vector<Figure>& recoveredCenterlines,
    double unitsPerMm) {
    // MXDC/XPS can emit the small fill-only polygons used to join two widened
    // stroke strips at a corner. Once both adjoining strips are reconstructed
    // as plotter centerlines, drawing the join polygon perimeter adds a small
    // five-edge loop at that corner. Suppress only the measured small-patch
    // shape when two independently recovered, non-collinear centerline ends
    // meet inside it. Standalone small filled artwork remains untouched.
    if (!source.visible || !source.filledOnly || source.points.size() != 6 ||
        !std::isfinite(unitsPerMm) || unitsPerMm <= 0.0)
        return false;

    const DevicePoint firstPoint = toDevicePoint(source.points.front(), unitsPerMm);
    const DevicePoint lastPoint = toDevicePoint(source.points.back(), unitsPerMm);
    if (!(firstPoint == lastPoint)) return false;

    std::vector<DevicePoint> uniqueVertices;
    uniqueVertices.reserve(5);
    for (const auto& point : source.points) {
        const DevicePoint device = toDevicePoint(point, unitsPerMm);
        if (std::find(uniqueVertices.begin(), uniqueVertices.end(), device) ==
            uniqueVertices.end())
            uniqueVertices.push_back(device);
    }
    if (uniqueVertices.size() != 5) return false;

    std::int64_t minX = uniqueVertices.front().x;
    std::int64_t maxX = uniqueVertices.front().x;
    std::int64_t minY = uniqueVertices.front().y;
    std::int64_t maxY = uniqueVertices.front().y;
    for (const auto& point : uniqueVertices) {
        minX = (std::min)(minX, point.x);
        maxX = (std::max)(maxX, point.x);
        minY = (std::min)(minY, point.y);
        maxY = (std::max)(maxY, point.y);
    }

    const double patchWidth = static_cast<double>(maxX - minX);
    const double patchHeight = static_cast<double>(maxY - minY);
    // The captured join patches are approximately one 0.34 mm stroke-width
    // square. Bound both axes so ordinary filled polygons are not mistaken for
    // line joins.
    const double minimumPatchSize = unitsPerMm * 0.15;
    const double maximumPatchSize = unitsPerMm * 0.60;
    if (patchWidth < minimumPatchSize || patchHeight < minimumPatchSize ||
        patchWidth > maximumPatchSize || patchHeight > maximumPatchSize)
        return false;

    struct StrokeEndpoint {
        std::size_t figureIndex{};
        DevicePoint point{};
        DevicePoint tangent{};
    };
    std::vector<StrokeEndpoint> endpoints;
    endpoints.reserve(recoveredCenterlines.size() * 2);
    for (std::size_t figureIndex = 0;
         figureIndex < recoveredCenterlines.size(); ++figureIndex) {
        const auto& centerline = recoveredCenterlines[figureIndex];
        if (centerline.points.size() < 2) continue;

        const DevicePoint start = toDevicePoint(centerline.points.front(), unitsPerMm);
        const DevicePoint next = toDevicePoint(centerline.points[1], unitsPerMm);
        const DevicePoint finish = toDevicePoint(centerline.points.back(), unitsPerMm);
        const DevicePoint previous =
            toDevicePoint(centerline.points[centerline.points.size() - 2], unitsPerMm);
        endpoints.push_back({
            figureIndex, start, {next.x - start.x, next.y - start.y}});
        endpoints.push_back({
            figureIndex, finish, {previous.x - finish.x, previous.y - finish.y}});
    }

    const double endpointTolerance = (std::max)(2.0, unitsPerMm * 0.05);
    for (std::size_t i = 0; i < endpoints.size(); ++i) {
        for (std::size_t j = i + 1; j < endpoints.size(); ++j) {
            const auto& first = endpoints[i];
            const auto& second = endpoints[j];
            if (first.figureIndex == second.figureIndex ||
                distanceUnits(first.point, second.point) > endpointTolerance ||
                parallelError(first.tangent, second.tangent) < 0.30)
                continue;

            const double x = static_cast<double>(first.point.x);
            const double y = static_cast<double>(first.point.y);
            if (x >= static_cast<double>(minX) - endpointTolerance &&
                x <= static_cast<double>(maxX) + endpointTolerance &&
                y >= static_cast<double>(minY) - endpointTolerance &&
                y <= static_cast<double>(maxY) + endpointTolerance)
                return true;
        }
    }
    return false;
}

std::vector<Figure> normalizeFilledOutlineStrips(
    const std::vector<Figure>& figures, double unitsPerMm) {
    std::vector<Figure> replacements(figures.size());
    std::vector<bool> replacedByCenterline(figures.size(), false);
    std::vector<Figure> recoveredCenterlines;
    recoveredCenterlines.reserve(figures.size());

    // Recover all long strips first. Join-patch classification needs to see
    // both adjacent centerlines, independent of their order in the XPS page.
    for (std::size_t i = 0; i < figures.size(); ++i) {
        if (!figures[i].visible) continue;
        Figure centerline;
        if (makeFilledOutlineCenterline(figures[i], unitsPerMm, centerline)) {
            replacements[i] = centerline;
            recoveredCenterlines.push_back(std::move(centerline));
            replacedByCenterline[i] = true;
        }
    }

    std::vector<Figure> normalized;
    normalized.reserve(figures.size());
    for (std::size_t i = 0; i < figures.size(); ++i) {
        const auto& figure = figures[i];
        if (!figure.visible) continue;
        if (replacedByCenterline[i]) {
            normalized.push_back(std::move(replacements[i]));
        } else if (!isSmallFilledJoinPatch(figure, recoveredCenterlines, unitsPerMm)) {
            normalized.push_back(figure);
        }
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
        if (!figure.visible || figure.points.size() < 2) continue;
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
        if (!figure.visible || figure.points.size() < 2) continue;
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

    // A genuinely blank FixedPage, including XPS figures with neither an
    // enabled Fill nor Stroke, is a successful no-op. It must not move the
    // plotter or emit a pen/page command. Visible geometry clipped completely
    // outside the requested media remains an explicit error.
    if (std::none_of(figures.begin(), figures.end(), [](const Figure& figure) {
            return figure.visible && figure.points.size() > 1;
        })) return {};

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

    // Recover GDI-widened fill-only strokes in source-page millimetres,
    // before Fit-to-sheet scaling and clipping. Their cap widths encode the
    // original pen width; scaling a Letter page down to a small roll must not
    // make a valid 0.34 mm stroke look like a sub-device hairline to classifier.
    for (auto& figure : transformed) {
        for (auto& point : figure.points) {
            point.x *= kDipToMm;
            point.y *= kDipToMm;
        }
    }
    transformed = normalizeFilledOutlineStrips(transformed, options.unitsPerMm);

    // Transform normalized geometry into physical sheet coordinates. Clipping
    // is against the selected roll, not the source document page.
    for (auto& figure : transformed) {
        for (auto& point : figure.points) {
            point.x = originXmm + point.x * scale;
            point.y = originYmm + point.y * scale;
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
