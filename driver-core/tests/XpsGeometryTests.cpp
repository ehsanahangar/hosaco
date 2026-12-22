#include "XpsGeometry.hpp"
#include "XpsJobConverter.hpp"
#include "XpsFontResources.hpp"
#include <cmath>
#include <iostream>
#include <stdexcept>
#include <string>

using hosaco::xps::Figure;
using hosaco::xps::Matrix;
using hosaco::xps::Point;
using hosaco::xps::Rect;

namespace {
bool near(double a, double b, double e = 1e-6) { return std::abs(a - b) <= e; }
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
bool rejectsPathData(const std::string& data) {
    try {
        (void)hosaco::xps::parsePathData(data);
    } catch (const std::invalid_argument&) {
        return true;
    }
    return false;
}
std::size_t countPenDownSegments(const std::string& pdl) {
    std::size_t count = 0;
    std::size_t begin = 0;
    while (begin < pdl.size()) {
        const auto end = pdl.find(';', begin);
        const std::string command = pdl.substr(begin, end == std::string::npos ? end : end - begin);
        if (command.rfind("PD", 0) == 0) {
            std::size_t pairs = 0;
            bool hasDigit = false;
            for (std::size_t i = 2; i < command.size(); ++i) {
                if (command[i] == ',') {
                    hasDigit = false;
                } else if (command[i] == '-' || (command[i] >= '0' && command[i] <= '9')) {
                    if (!hasDigit) {
                        hasDigit = true;
                        if (i == 2 || command[i - 1] == ',') ++pairs;
                    }
                }
            }
            count += pairs / 2;
        }
        if (end == std::string::npos) break;
        begin = end + 1;
    }
    return count;
}

void testPageOptionsOverlayIsAtomic() {
    hosaco::xps::PageOptions inherited;
    inherited.mediaWidthMm = 123.0;
    inherited.mediaLengthMm = 4567.0;
    inherited.marginMm = 4.0;
    inherited.offsetXmm = 5.0;
    inherited.offsetYmm = -7.0;
    inherited.rotationDegrees = 90;
    inherited.placementMode = 2;

    // Simulate a malformed scoped ticket that has already yielded some valid
    // fields before a later parameter fails. None of its partial values may leak.
    const bool malformedCommitted = hosaco::xps::applyPageOptionsAtomically(
        inherited, [](hosaco::xps::PageOptions& candidate) {
            candidate.mediaWidthMm = 630.0;
            candidate.offsetXmm = 99.0;
            candidate.offsetYmm = 88.0;
            return false;
        });
    require(!malformedCommitted, "malformed child PrintTicket must not commit");
    require(inherited.mediaWidthMm == 123.0 && inherited.mediaLengthMm == 4567.0 &&
            inherited.marginMm == 4.0 && inherited.offsetXmm == 5.0 &&
            inherited.offsetYmm == -7.0 && inherited.rotationDegrees == 90 &&
            inherited.placementMode == 2,
            "malformed child PrintTicket must leave all inherited job settings unchanged");

    const bool validCommitted = hosaco::xps::applyPageOptionsAtomically(
        inherited, [](hosaco::xps::PageOptions& candidate) {
            candidate.offsetXmm = -12.0;
            candidate.offsetYmm = 31.0;
            return true;
        });
    require(validCommitted && inherited.offsetXmm == -12.0 && inherited.offsetYmm == 31.0 &&
            inherited.mediaWidthMm == 123.0 && inherited.mediaLengthMm == 4567.0,
            "valid child PrintTicket overlays only the parsed fields");
}
}


void testXpsFontResourceHelpers() {
    using namespace hosaco::xps;

    XpsFontPartReference reference;
    require(parseXpsFontPartReference(
        L"../Resources/Fonts/00112233-4455-6677-8899-aabbccddeeff.odttf",
        reference), "parse obfuscated XPS FontUri");
    require(reference.partUri ==
        L"../Resources/Fonts/00112233-4455-6677-8899-aabbccddeeff.odttf" &&
        !reference.hasCollectionFaceIndex,
        "preserve FontUri part path without a fragment");

    std::array<std::uint8_t, 16> key{};
    require(getXpsFontObfuscationKey(reference, key),
            "extract ECMA-388 obfuscated-font key");
    const std::array<std::uint8_t, 16> expectedKey = {
        0xff, 0xee, 0xdd, 0xcc, 0xbb, 0xaa, 0x99, 0x88,
        0x77, 0x66, 0x55, 0x44, 0x33, 0x22, 0x11, 0x00
    };
    require(key == expectedKey, "GUID text is converted to the ECMA-388 XOR byte order");

    // Regression vector copied from an independently inspected WPF XPS font
    // package. WPF's DeobfuscatingStream starts at GUID byte 15 and walks
    // backwards, so the 16-byte XOR sequence is the reverse of canonical GUID
    // hex byte pairs.
    XpsFontPartReference wpfFixtureReference;
    require(parseXpsFontPartReference(
        L"/Resources/98832966-28eb-437e-9042-ecbaa0cb06a2.ODTTF",
        wpfFixtureReference), "parse real WPF XPS ODTTF FontUri");
    std::array<std::uint8_t, 16> wpfFixtureKey{};
    const std::array<std::uint8_t, 16> expectedWpfFixtureKey = {
        0xa2, 0x06, 0xcb, 0xa0, 0xba, 0xec, 0x42, 0x90,
        0x7e, 0x43, 0xeb, 0x28, 0x66, 0x29, 0x83, 0x98
    };
    require(getXpsFontObfuscationKey(wpfFixtureReference, wpfFixtureKey) &&
            wpfFixtureKey == expectedWpfFixtureKey,
            "WPF XPS ODTTF FontUri must match the canonical reverse-GUID XOR sequence");

    XpsFontPartReference collectionReference;
    require(parseXpsFontPartReference(
        L"/Documents/1/Resources/Fonts/00112233-4455-6677-8899-aabbccddeeff.odttc#3",
        collectionReference), "parse TrueType Collection FontUri fragment");
    require(collectionReference.hasCollectionFaceIndex &&
            collectionReference.collectionFaceIndex == 3 &&
            collectionReference.partUri.find(L'#') == std::wstring::npos,
            "split TTC face index from the resource part URI");
    std::array<std::uint8_t, 16> collectionKey{};
    require(getXpsFontObfuscationKey(collectionReference, collectionKey) &&
            collectionKey == expectedKey,
            "TTC face fragment does not change font obfuscation key");

    XpsFontPartReference invalidReference;
    require(!parseXpsFontPartReference(L"/Fonts/font.odttf#not-a-number", invalidReference),
            "reject non-numeric TTC face index");
    require(!parseXpsFontPartReference(L"/Fonts/font.odttf#42949672960", invalidReference),
            "reject overflowing TTC face index");
    require(!parseXpsFontPartReference(L"/Fonts/font.odttf?download=1", invalidReference),
            "reject query-bearing FontUri");
    require(!parseXpsFontPartReference(L"/Fonts/font.odttf\\\\evil", invalidReference),
            "reject backslash in OPC FontUri");
    require(!parseXpsFontPartReference(L"/Fonts/", invalidReference),
            "reject FontUri without a final part name");

    XpsFontPartReference nonGuidReference;
    require(parseXpsFontPartReference(L"/Fonts/ordinary-font.ttf", nonGuidReference),
            "parse a non-obfuscated embedded font part URI");
    std::array<std::uint8_t, 16> unusedKey{};
    require(!getXpsFontObfuscationKey(nonGuidReference, unusedKey),
            "do not infer obfuscation from an ordinary font filename");

    std::vector<std::uint8_t> original(40);
    for (std::size_t i = 0; i < original.size(); ++i)
        original[i] = static_cast<std::uint8_t>(i + 1);
    std::vector<std::uint8_t> obfuscated = original;
    for (std::size_t i = 0; i < 32; ++i)
        obfuscated[i] ^= expectedKey[i % expectedKey.size()];
    require(deobfuscateXpsFontData(obfuscated, expectedKey),
            "de-obfuscate a font buffer with at least 32 bytes");
    require(obfuscated == original,
            "font de-obfuscation restores exactly the original buffer");

    std::vector<std::uint8_t> tooShort(31, 0x5a);
    const auto shortBefore = tooShort;
    require(!deobfuscateXpsFontData(tooShort, expectedKey) && tooShort == shortBefore,
            "short font buffers fail without partial mutation");
}

int main() {
    try {
        testPageOptionsOverlayIsAtomic();
        testXpsFontResourceHelpers();

        // Basic closed rectangle and implicit repeated line coordinates.
        auto square = hosaco::xps::parsePathData("F0 M 0,0 L 10,0 10,10 0,10 Z");
        require(square.size() == 1, "square: figure count");
        require(square[0].closed, "square: closed flag");
        require(square[0].points.size() == 5, "square: point count");
        require(near(square[0].points[0].x, 0) && near(square[0].points[0].y, 0), "square: first point");
        require(near(square[0].points[2].x, 10) && near(square[0].points[2].y, 10), "square: corner point");
        require(near(square[0].points.back().x, 0) && near(square[0].points.back().y, 0), "square: closing point");

        // Relative line commands and H/V handling.
        auto rel = hosaco::xps::parsePathData("m 2,3 h 5 v 4 l -5,-4");
        require(rel.size() == 1 && rel[0].points.size() == 4, "relative path shape");
        require(near(rel[0].points[1].x, 7) && near(rel[0].points[1].y, 3), "relative H");
        require(near(rel[0].points[2].x, 7) && near(rel[0].points[2].y, 7), "relative V");
        require(near(rel[0].points[3].x, 2) && near(rel[0].points[3].y, 3), "relative L");

        // Cubic and quadratic curves must flatten to more than their endpoints.
        auto cubic = hosaco::xps::parsePathData("M0,0 C0,10 10,10 10,0", 0.1);
        require(cubic.size() == 1 && cubic[0].points.size() > 3, "cubic curve flattening");
        auto quad = hosaco::xps::parsePathData("M0,0 Q5,10 10,0", 0.1);
        require(quad.size() == 1 && quad[0].points.size() > 3, "quadratic curve flattening");

        // Elliptical arc path command and all large-arc / sweep combinations.
        auto arc = hosaco::xps::parsePathData("M0,0 A10,10 0 0,1 20,0", 0.25);
        require(arc.size() == 1 && arc[0].points.size() > 3, "arc flattening");
        require(near(arc[0].points.back().x, 20) && near(arc[0].points.back().y, 0), "arc endpoint");

        auto smallClockwiseArc = hosaco::xps::parsePathData("M0,0 A12,10 0 0,1 18,0", 0.1);
        auto smallCounterclockwiseArc = hosaco::xps::parsePathData("M0,0 A12,10 0 0,0 18,0", 0.1);
        auto largeClockwiseArc = hosaco::xps::parsePathData("M0,0 A12,10 0 1,1 18,0", 0.1);
        auto largeCounterclockwiseArc = hosaco::xps::parsePathData("M0,0 A12,10 0 1,0 18,0", 0.1);
        require(smallClockwiseArc.size() == 1 && smallCounterclockwiseArc.size() == 1 &&
                largeClockwiseArc.size() == 1 && largeCounterclockwiseArc.size() == 1,
                "all ArcSegment large-arc/sweep combinations produce one figure");
        require(largeClockwiseArc[0].points.size() > smallClockwiseArc[0].points.size() &&
                largeCounterclockwiseArc[0].points.size() > smallCounterclockwiseArc[0].points.size(),
                "large-arc flag selects the major arc for both sweep directions");
        auto yBounds = [](const Figure& figure) {
            double minimum = std::numeric_limits<double>::infinity();
            double maximum = -std::numeric_limits<double>::infinity();
            for (const auto& point : figure.points) {
                minimum = std::min(minimum, point.y);
                maximum = std::max(maximum, point.y);
            }
            return std::pair<double, double>{minimum, maximum};
        };
        const auto smallClockwiseBounds = yBounds(smallClockwiseArc[0]);
        const auto smallCounterclockwiseBounds = yBounds(smallCounterclockwiseArc[0]);
        require(smallClockwiseBounds.first < -0.1 && smallClockwiseBounds.second <= 1e-6,
                "clockwise small arc follows the upper side in XPS coordinates");
        require(smallCounterclockwiseBounds.first >= -1e-6 && smallCounterclockwiseBounds.second > 0.1,
                "counterclockwise small arc follows the lower side in XPS coordinates");
        for (const auto* figure : {&smallClockwiseArc[0], &smallCounterclockwiseArc[0],
                                   &largeClockwiseArc[0], &largeCounterclockwiseArc[0]}) {
            require(near(figure->points.front().x, 0) && near(figure->points.front().y, 0) &&
                    near(figure->points.back().x, 18) && near(figure->points.back().y, 0),
                    "all arc flag combinations preserve exact endpoints");
        }
        auto rotatedArc = hosaco::xps::parsePathData("M0,0 A12,10 30 0,1 18,0", 0.1);
        require(rotatedArc.size() == 1 && rotatedArc[0].points.size() > 3 &&
                near(rotatedArc[0].points.back().x, 18) && near(rotatedArc[0].points.back().y, 0),
                "rotated elliptical arc preserves endpoint");
        require(!near(rotatedArc[0].points[1].x, smallClockwiseArc[0].points[1].x, 1e-3) ||
                !near(rotatedArc[0].points[1].y, smallClockwiseArc[0].points[1].y, 1e-3),
                "arc rotation angle changes the flattened path");

        require(rejectsPathData("M0,0 A12,10 0 2,1 18,0"),
                "invalid large-arc flag is rejected");
        require(rejectsPathData("M0,0 A12,10 0 0,-1 18,0"),
                "invalid sweep flag is rejected");
        require(rejectsPathData("M0,0 C1,1 2,2"),
                "incomplete cubic segment is rejected");
        require(rejectsPathData("M0,0 Q1,1"),
                "incomplete quadratic segment is rejected");

        // XPS six-value affine matrix parsing and application.
        Matrix translate = Matrix::parse("1,0,0,1,5,10");
        Point moved = translate.apply({2, 3});
        require(near(moved.x, 7) && near(moved.y, 13), "affine translation");

        // MXDC/LibreCAD emits an explicit axis-aligned rectangular Canvas.Clip.
        Rect libreCadClip{};
        require(hosaco::xps::parseAxisAlignedRectClip(
            "M 0,0 L 0,527.2 408.16,527.2 408.16,0 z", libreCadClip),
            "LibreCAD Canvas.Clip rectangle parsing");
        require(near(libreCadClip.xmin, 0) && near(libreCadClip.ymin, 0) &&
                near(libreCadClip.xmax, 408.16) && near(libreCadClip.ymax, 527.2),
                "LibreCAD Canvas.Clip rectangle bounds");

        // A Canvas transform is also applied to its clip; translations stay rectangular.
        Rect translatedClip{};
        require(hosaco::xps::transformAxisAlignedRect(
            libreCadClip, Matrix::parse("1,0,0,1,12,24"), translatedClip),
            "translated rectangular Canvas.Clip");
        require(near(translatedClip.xmin, 12) && near(translatedClip.ymin, 24) &&
                near(translatedClip.xmax, 420.16) && near(translatedClip.ymax, 551.2),
                "translated Canvas.Clip bounds");

        // The user's LibreCAD OXPS uses Path.Clip (not Canvas.Clip) on a
        // translated cubic circle. The clip and path share the effective
        // RenderTransform, as required by OpenXPS rendering rules.
        const std::string libreCadCircleData =
            "F1 M 0,0 C 0,225.44 -182.88,408.16 -408.32,408.16 "
            "-633.76,408.16 -816.48,225.44 -816.48,0 "
            "-816.48,-225.44 -633.76,-408.16 -408.32,-408.16 "
            "-182.88,-408.16 0,-225.44 0,0 z";
        const std::string libreCadPathClip =
            "M -816.48,-408.8 L -0.48,-408.8 -0.48,408.96 -816.48,408.96 z";
        const Matrix libreCadPathTransform = Matrix::parse("1,0,0,1,816.48,527.84");
        auto libreCadCircle = hosaco::xps::parsePathData(libreCadCircleData, 0.25);
        require(libreCadCircle.size() == 1 && libreCadCircle[0].closed &&
                libreCadCircle[0].points.size() > 20,
                "LibreCAD Path.Clip cubic path parsing");
        libreCadCircle = hosaco::xps::applyTransform(libreCadCircle, libreCadPathTransform);
        require(hosaco::xps::applyAxisAlignedRectClip(
                    libreCadCircle, libreCadPathClip, libreCadPathTransform),
                "LibreCAD Path.Clip rectangle parsing and effective transform");
        require(!libreCadCircle.empty(), "LibreCAD Path.Clip preserved visible circle geometry");
        double circleMinX = std::numeric_limits<double>::infinity();
        double circleMinY = std::numeric_limits<double>::infinity();
        double circleMaxX = -std::numeric_limits<double>::infinity();
        double circleMaxY = -std::numeric_limits<double>::infinity();
        for (const auto& fig : libreCadCircle) for (const auto& pt : fig.points) {
            circleMinX = std::min(circleMinX, pt.x);
            circleMinY = std::min(circleMinY, pt.y);
            circleMaxX = std::max(circleMaxX, pt.x);
            circleMaxY = std::max(circleMaxY, pt.y);
            require(pt.x >= -1e-6 && pt.x <= 816.0 + 1e-6 &&
                    pt.y >= 119.04 - 1e-6 && pt.y <= 936.8 + 1e-6,
                    "LibreCAD Path.Clip point outside transformed rectangular clip");
        }
        require(near(circleMinX, 0.0, 1e-5) && near(circleMaxX, 816.0, 1e-5),
                "LibreCAD Path.Clip transformed horizontal bounds");

        // A separate crossing segment proves that Path.Clip actually trims geometry.
        auto crossingPath = hosaco::xps::parsePathData("M -5,5 L15,5");
        require(hosaco::xps::applyAxisAlignedRectClip(
                    crossingPath, "M0,0 L10,0 10,10 0,10 z", Matrix{}),
                "Path.Clip clips a line with an explicit rectangle");
        require(crossingPath.size() == 1 && crossingPath[0].points.size() == 2 &&
                near(crossingPath[0].points.front().x, 0.0) &&
                near(crossingPath[0].points.back().x, 10.0),
                "Path.Clip trims line to rectangle bounds");

        // Unsupported Path.Clip shapes fail closed and leave the input unchanged.
        auto unsupportedPath = hosaco::xps::parsePathData("M -5,5 L15,5");
        require(!hosaco::xps::applyAxisAlignedRectClip(
                    unsupportedPath, "M0,0 L10,0 5,10 z", Matrix{}),
                "non-rectangular Path.Clip rejected");
        require(unsupportedPath[0].points.front().x == -5.0 &&
                unsupportedPath[0].points.back().x == 15.0,
                "rejected Path.Clip does not mutate geometry");

        // Non-rectangular clips and rotated/sheared rectangles must be rejected, not ignored.
        Rect unsupportedClip{};
        require(!hosaco::xps::parseAxisAlignedRectClip(
            "M0,0 L10,0 5,10 Z", unsupportedClip),
            "non-rectangular Canvas.Clip rejected");
        const double diagonal = std::sqrt(0.5);
        Matrix rotate45{diagonal, diagonal, -diagonal, diagonal, 0, 0};
        require(!hosaco::xps::transformAxisAlignedRect(
            libreCadClip, rotate45, unsupportedClip),
            "rotated non-axis-aligned Canvas.Clip rejected");

        // Liang-Barsky clipping keeps every generated vertex in the requested region.
        auto clipped = hosaco::xps::clipFigures(
            hosaco::xps::parsePathData("M-5,5 L15,5 L15,15"), 0, 0, 10, 10);
        require(!clipped.empty(), "clipping produced no figures");
        for (const auto& fig : clipped) for (const auto& pt : fig.points) {
            require(pt.x >= -1e-6 && pt.x <= 10 + 1e-6 && pt.y >= -1e-6 && pt.y <= 10 + 1e-6,
                    "clipped point outside rectangle");
        }


        auto libreCadRectangle = hosaco::xps::parsePathData(
            "F1 M 170.72,310.24 L 229.6,310.24 M 229.6,310.24 L 229.6,256.16 "
            "M 229.6,256.16 L 170.72,256.16 M 170.72,256.16 L 170.72,310.24");
        const auto insideLibreCadClip = hosaco::xps::clipFigures(
            libreCadRectangle, libreCadClip.xmin, libreCadClip.ymin,
            libreCadClip.xmax, libreCadClip.ymax);
        require(insideLibreCadClip.size() == libreCadRectangle.size(),
                "LibreCAD paths fully inside the Canvas.Clip remain present");

        // A clipped fill-only stroke outline must remain a closed polygon:
        // the clip boundary supplies the new end caps needed by centerline recovery.
        const double clipDipPerMm = 96.0 / 25.4;
        const auto clipToDip = [clipDipPerMm](double mm) { return mm * clipDipPerMm; };
        Figure clippedFilledStrip;
        clippedFilledStrip.closed = true;
        clippedFilledStrip.filledOnly = true;
        clippedFilledStrip.points = {
            {clipToDip(10.0), clipToDip(49.83)},
            {clipToDip(10.0), clipToDip(50.17)},
            {clipToDip(90.0), clipToDip(50.17)},
            {clipToDip(90.0), clipToDip(49.83)},
            {clipToDip(10.0), clipToDip(49.83)}
        };
        auto clippedFilledFigures = std::vector<Figure>{clippedFilledStrip};
        const std::string clipPathDip =
            "M113.3858267717,0 L264.5669291339,0 264.5669291339,377.9527559055 "
            "113.3858267717,377.9527559055 z";
        require(hosaco::xps::applyAxisAlignedRectClip(
                    clippedFilledFigures, clipPathDip, Matrix{}),
                "fill-only outline Path.Clip rectangle accepted");
        require(clippedFilledFigures.size() == 1 &&
                clippedFilledFigures[0].closed && clippedFilledFigures[0].filledOnly &&
                clippedFilledFigures[0].points.size() == 5,
                "clipped fill-only rectangle retains closed topology and fill semantics");
        bool hasLeftClipCap = false, hasRightClipCap = false;
        for (size_t i = 1; i < clippedFilledFigures[0].points.size(); ++i) {
            const Point a = clippedFilledFigures[0].points[i - 1];
            const Point b = clippedFilledFigures[0].points[i];
            const bool spansStrip =
                std::abs(std::abs(a.y - b.y) - clipToDip(0.34)) < 1e-6;
            if (spansStrip && near(a.x, clipToDip(30.0)) &&
                near(b.x, clipToDip(30.0))) hasLeftClipCap = true;
            if (spansStrip && near(a.x, clipToDip(70.0)) &&
                near(b.x, clipToDip(70.0))) hasRightClipCap = true;
        }
        require(hasLeftClipCap && hasRightClipCap,
                "polygon clip adds both clip-boundary end caps");
        hosaco::xps::PageOptions clippedStripOptions;
        clippedStripOptions.mediaWidthMm = 100.0;
        clippedStripOptions.mediaLengthMm = 100.0;
        const double clippedStripDip = clipToDip(100.0);
        const auto clippedStripPdl = hosaco::xps::buildPageJob(
            clippedFilledFigures, clippedStripDip, clippedStripDip, clippedStripOptions);
        require(clippedStripPdl == "\r\n;PR;PU;PU1200,2000;PD1600,0;PU;!PG;",
                "clipped 0.34 mm fill-only outline still reduces to one centerline");

        // XPS Fill closes a PathFigure implicitly even when IsClosed is false.
        // The clipper must add the implicit final edge before clipping the area.
        Figure implicitlyClosedStrip = clippedFilledStrip;
        implicitlyClosedStrip.closed = false;
        implicitlyClosedStrip.points.pop_back();
        auto implicitFillResult = std::vector<Figure>{implicitlyClosedStrip};
        require(hosaco::xps::applyAxisAlignedRectClip(
                    implicitFillResult, clipPathDip, Matrix{}),
                "implicitly closed fill-only PathFigure Clip accepted");
        require(implicitFillResult.size() == 1 &&
                implicitFillResult[0].closed && implicitFillResult[0].filledOnly &&
                implicitFillResult[0].points.size() == 5,
                "implicitly closed XPS fill gains explicit closed topology after clipping");

        // A convex fill entirely outside the clip rectangle must disappear,
        // not leak open fragments or a zero-area contour.
        Figure outsideFilled;
        outsideFilled.filledOnly = true;
        outsideFilled.points = {
            {clipToDip(110.0), clipToDip(10.0)},
            {clipToDip(120.0), clipToDip(10.0)},
            {clipToDip(120.0), clipToDip(20.0)},
            {clipToDip(110.0), clipToDip(20.0)}
        };
        const auto outsideResult = hosaco::xps::clipFigures(
            std::vector<Figure>{outsideFilled}, 0.0, 0.0,
            clipToDip(100.0), clipToDip(100.0));
        require(outsideResult.empty(),
                "fully outside convex fill is removed without zero-area fragments");

        // The conservative non-convex fallback must still honor XPS Fill's
        // implicit final edge. Here the first three edges miss the clip box;
        // only the implicit closing edge crosses it.
        Figure nonConvexImplicitFill;
        nonConvexImplicitFill.filledOnly = true;
        nonConvexImplicitFill.points = {
            {-10.0, 0.0}, {-10.0, -10.0}, {-5.0, -15.0},
            {-4.0, -8.0}, {-3.0, -15.0}, {10.0, 0.0}
        };
        const auto nonConvexClosingEdge = hosaco::xps::clipFigures(
            std::vector<Figure>{nonConvexImplicitFill}, 0.0, 0.0, 2.0, 2.0);
        require(nonConvexClosingEdge.size() == 1 &&
                nonConvexClosingEdge[0].filledOnly &&
                nonConvexClosingEdge[0].points.size() == 2 &&
                near(nonConvexClosingEdge[0].points[0].y, 0.0) &&
                near(nonConvexClosingEdge[0].points[1].y, 0.0) &&
                near(std::min(nonConvexClosingEdge[0].points[0].x,
                              nonConvexClosingEdge[0].points[1].x), 0.0) &&
                near(std::max(nonConvexClosingEdge[0].points[0].x,
                              nonConvexClosingEdge[0].points[1].x), 2.0),
                "non-convex fill fallback clips the implicit closing edge");

        // Concave fill clipping must preserve area topology, not merely clip
        // contour segments. The U-shape intersects this horizontal band in two
        // disconnected rectangles; each component must be a closed fill contour.
        Figure uShape;
        uShape.filledOnly = true;
        uShape.points = {
            {0.0, 0.0}, {10.0, 0.0}, {10.0, 10.0}, {7.0, 10.0},
            {7.0, 3.0}, {3.0, 3.0}, {3.0, 10.0}, {0.0, 10.0}
        };
        const auto clippedU = hosaco::xps::clipFigures(
            std::vector<Figure>{uShape}, -1.0, 5.0, 11.0, 9.0);
        require(clippedU.size() == 2,
                "U-shaped concave fill clipped across its arms yields two components");
        for (const auto& component : clippedU) {
            require(component.filledOnly && component.closed &&
                    component.points.size() == 5,
                    "each clipped U component remains a closed rectangular fill");
        }
        const auto clippedUOpening = hosaco::xps::clipFigures(
            std::vector<Figure>{uShape}, 4.0, 5.0, 6.0, 9.0);
        require(clippedUOpening.empty(),
                "a clip rectangle wholly inside the unfilled U opening stays empty");

        // An L-shaped concave fill remains one connected component after clipping.
        Figure lShape;
        lShape.filledOnly = true;
        lShape.points = {
            {0.0, 0.0}, {10.0, 0.0}, {10.0, 3.0},
            {3.0, 3.0}, {3.0, 10.0}, {0.0, 10.0}
        };
        const auto clippedL = hosaco::xps::clipFigures(
            std::vector<Figure>{lShape}, 2.0, 2.0, 8.0, 8.0);
        require(clippedL.size() == 1 && clippedL[0].filledOnly &&
                clippedL[0].closed && clippedL[0].points.size() == 7,
                "L-shaped concave fill remains one closed component after clipping");
        double clippedLArea2 = 0.0;
        for (size_t i = 0; i + 1 < clippedL[0].points.size(); ++i) {
            const Point a = clippedL[0].points[i];
            const Point b = clippedL[0].points[i + 1];
            clippedLArea2 += a.x * b.y - b.x * a.y;
        }
        require(near(std::abs(clippedLArea2) * 0.5, 11.0),
                "L-shaped clipped fill preserves the expected 11 square-unit area");

        // A clip rectangle may sit wholly inside one arm of a concave fill.
        // No source edge crosses the clip interior in this case; the clipper
        // must still emit the four clip-boundary edges as one closed component.
        const auto clippedInsideConcaveArm = hosaco::xps::clipFigures(
            std::vector<Figure>{lShape}, 0.5, 4.0, 2.5, 8.0);
        require(clippedInsideConcaveArm.size() == 1 &&
                clippedInsideConcaveArm[0].filledOnly &&
                clippedInsideConcaveArm[0].closed &&
                clippedInsideConcaveArm[0].points.size() == 5,
                "clip rectangle fully contained in a concave fill remains a closed component");
        double containedClipArea2 = 0.0;
        for (size_t i = 0; i + 1 < clippedInsideConcaveArm[0].points.size(); ++i) {
            const Point a = clippedInsideConcaveArm[0].points[i];
            const Point b = clippedInsideConcaveArm[0].points[i + 1];
            containedClipArea2 += a.x * b.y - b.x * a.y;
        }
        require(near(std::abs(containedClipArea2) * 0.5, 8.0),
                "contained concave clip preserves the entire 2x4 rectangle area");

        // Self-intersecting filled figures use the conservative segment fallback.
        // Preserve the visible crossing fragments without inventing a closed area.
        Figure selfIntersectingFill;
        selfIntersectingFill.filledOnly = true;
        selfIntersectingFill.points = {
            {-5.0, -5.0}, {15.0, 15.0}, {-5.0, 15.0}, {15.0, -5.0}
        };
        const auto clippedSelfIntersecting = hosaco::xps::clipFigures(
            std::vector<Figure>{selfIntersectingFill}, 0.0, 0.0, 10.0, 10.0);
        require(!clippedSelfIntersecting.empty(),
                "self-intersecting fill retains its conservative visible segment fallback");
        for (const auto& fragment : clippedSelfIntersecting) {
            require(fragment.filledOnly && !fragment.closed,
                    "self-intersecting fill fallback does not invent a closed polygon");
            for (const auto& point : fragment.points) {
                require(point.x >= -1e-8 && point.x <= 10.0 + 1e-8 &&
                        point.y >= -1e-8 && point.y <= 10.0 + 1e-8,
                        "self-intersecting fill fallback remains inside the clip rectangle");
            }
        }

        // A regular pentagram turns in one direction at every vertex, so a
        // cross-product-sign-only test can misclassify it as convex. Its total
        // turn is 4*pi, not 2*pi, and it must take the open segment fallback.
        Figure selfIntersectingStar;
        selfIntersectingStar.filledOnly = true;
        selfIntersectingStar.points = {
            {5.0, 0.0}, {7.939, 9.045}, {0.245, 3.455},
            {9.755, 3.455}, {2.061, 9.045}
        };
        const auto clippedStar = hosaco::xps::clipFigures(
            std::vector<Figure>{selfIntersectingStar}, 0.0, 0.0, 10.0, 10.0);
        require(clippedStar.size() == 1 && clippedStar[0].filledOnly &&
                !clippedStar[0].closed && clippedStar[0].points.size() == 6,
                "self-intersecting pentagram is not misclassified as a convex closed fill");
        for (const auto& point : clippedStar[0].points) {
            require(point.x >= -1e-8 && point.x <= 10.0 + 1e-8 &&
                    point.y >= -1e-8 && point.y <= 10.0 + 1e-8,
                    "pentagram fallback remains inside the clip rectangle");
        }

        // A zero-area filled contour also falls back to clipped segments; it must
        // not be promoted to a closed fill polygon or emit coordinates outside Clip.
        Figure zeroAreaFill;
        zeroAreaFill.filledOnly = true;
        zeroAreaFill.points = {{-5.0, 5.0}, {5.0, 5.0}, {15.0, 5.0}};
        const auto clippedZeroArea = hosaco::xps::clipFigures(
            std::vector<Figure>{zeroAreaFill}, 0.0, 0.0, 10.0, 10.0);
        require(!clippedZeroArea.empty(),
                "zero-area fill preserves visible fallback segments");
        for (const auto& fragment : clippedZeroArea) {
            require(fragment.filledOnly && !fragment.closed,
                    "zero-area fill is not emitted as a closed area contour");
            for (const auto& point : fragment.points) {
                require(point.x >= -1e-8 && point.x <= 10.0 + 1e-8 &&
                        point.y >= -1e-8 && point.y <= 10.0 + 1e-8,
                        "zero-area fill fallback remains inside the clip rectangle");
            }
        }

        // Stroke semantics must retain the legacy open-segment clipping behavior.
        auto clippedStrokedFigures = std::vector<Figure>{clippedFilledStrip};
        clippedStrokedFigures[0].filledOnly = false;
        const auto clippedStroked = hosaco::xps::clipFigures(
            clippedStrokedFigures, clipToDip(30.0), 0.0,
            clipToDip(70.0), clipToDip(100.0));
        require(clippedStroked.size() == 2 &&
                !clippedStroked[0].closed && !clippedStroked[1].closed,
                "ordinary stroked paths keep legacy open-segment clipping behavior");

        // FixedPage DIP -> HC-630 command conversion. The default head-stop origin is
        // the selected media edge: no hidden 10 mm insertion is added.
        const double dip40 = 40.0 * 96.0 / 25.4;
        auto pageSquare = hosaco::xps::parsePathData(
            "M0,0 L151.1811023622,0 151.1811023622,151.1811023622 0,151.1811023622 Z");
        hosaco::xps::PageOptions pageOptions;
        pageOptions.mediaWidthMm = 40.0;
        pageOptions.mediaLengthMm = 40.0;
        std::cout << "[LayoutTest] current-head local origin\n";
        const std::string pagePdl = hosaco::xps::buildPageJob(pageSquare, dip40, dip40, pageOptions);
        const std::string expectedPagePdl =
            "\r\n;PR;PU;PU0,0;PD1600,0,0,1600,-1600,0,0,-1600;PU;!PG;";
        require(pagePdl == expectedPagePdl, "FixedPage DIP conversion begins at the operator-set current head position");

        // A truly blank page is a no-op; geometry that exists but falls
        // completely outside the selected roll is a real layout error.
        const std::vector<Figure> blankPageFigures;
        hosaco::xps::PageOptions blankPageOptions;
        blankPageOptions.mediaWidthMm = 40.0;
        blankPageOptions.mediaLengthMm = 40.0;
        require(hosaco::xps::buildPageJob(
                    blankPageFigures, dip40, dip40, blankPageOptions).empty(),
                "A genuinely blank FixedPage must complete without emitting plotter commands.");

        const auto fullyClippedFigures =
            hosaco::xps::parsePathData("M1000,0 L1100,0");
        bool fullyClippedRejected = false;
        try {
            (void)hosaco::xps::buildPageJob(
                fullyClippedFigures, dip40, dip40, blankPageOptions);
        } catch (const std::runtime_error&) {
            fullyClippedRejected = true;
        }
        require(fullyClippedRejected,
                "Non-empty geometry clipped fully outside the media must remain an explicit error.");

        // Per-job offsets are applied before clipping and use X=width, Y=feed.
        const auto offsetProbe = hosaco::xps::parsePathData("M0,0 L75.5905511811,0");
        hosaco::xps::PageOptions offsetOptions;
        offsetOptions.mediaWidthMm = 40.0;
        offsetOptions.mediaLengthMm = 40.0;
        offsetOptions.offsetXmm = 5.0;
        offsetOptions.offsetYmm = 7.0;
        std::cout << "[LayoutTest] X/Y offsets\n";
        const auto offsetPdl = hosaco::xps::buildPageJob(offsetProbe, dip40, dip40, offsetOptions);
        require(offsetPdl == "\r\n;PR;PU;PU200,280;PD800,0;PU;!PG;",
                "Per-job X/Y offsets shift geometry in physical millimetres");

        // Center and Fit are actual geometry transforms, not preview-only flags.
        hosaco::xps::PageOptions centerOptions;
        centerOptions.mediaWidthMm = 100.0;
        centerOptions.mediaLengthMm = 100.0;
        centerOptions.placementMode = 1;
        std::cout << "[LayoutTest] center placement\n";
        const auto centerPdl = hosaco::xps::buildPageJob(offsetProbe, dip40, dip40, centerOptions);
        require(centerPdl == "\r\n;PR;PU;PU1200,1200;PD800,0;PU;!PG;",
                "Center placement positions the source page at the physical sheet center");

        hosaco::xps::PageOptions fitOptions;
        fitOptions.mediaWidthMm = 30.0;
        fitOptions.mediaLengthMm = 30.0;
        fitOptions.placementMode = 2;
        std::cout << "[LayoutTest] fit-to-sheet\n";
        const auto fitPdl = hosaco::xps::buildPageJob(offsetProbe, dip40, dip40, fitOptions);
        require(fitPdl == "\r\n;PR;PU;PU0,0;PD600,0;PU;!PG;",
                "Fit-to-sheet scales the artwork to the requested media");

        // Regression: asymmetric HC-630 roll dimensions stay width-X / feed-Y.
        // The 20 x 10 mm source page is centered on each requested media size.
        const auto asymmetricMediaProbe = hosaco::xps::parsePathData(
            "M0,0 L37.7952755906,0"); // 10 mm horizontal stroke
        const double sourcePageWidthDip = 20.0 * 96.0 / 25.4;
        const double sourcePageLengthDip = 10.0 * 96.0 / 25.4;

        hosaco::xps::PageOptions media63x100Options;
        media63x100Options.mediaWidthMm = 63.0;
        media63x100Options.mediaLengthMm = 100.0;
        media63x100Options.placementMode = 1;
        const auto media63x100Pdl = hosaco::xps::buildPageJob(
            asymmetricMediaProbe, sourcePageWidthDip, sourcePageLengthDip, media63x100Options);
        if (media63x100Pdl != "\r\n;PR;PU;PU860,1800;PD400,0;PU;!PG;")
            throw std::runtime_error("63 x 100 mm media PDL mismatch; actual: " + media63x100Pdl);

        hosaco::xps::PageOptions media123x4567Options;
        media123x4567Options.mediaWidthMm = 123.0;
        media123x4567Options.mediaLengthMm = 4567.0;
        media123x4567Options.placementMode = 1;
        const auto media123x4567Pdl = hosaco::xps::buildPageJob(
            asymmetricMediaProbe, sourcePageWidthDip, sourcePageLengthDip, media123x4567Options);
        if (media123x4567Pdl != "\r\n;PR;PU;PU2060,91140;PD400,0;PU;!PG;")
            throw std::runtime_error("123 x 4567 mm media PDL mismatch; actual: " + media123x4567Pdl);

        // A 90-degree artwork rotation swaps source axes but preserves physical media axes.
        const auto rotationProbe = hosaco::xps::parsePathData("M0,0 L75.5905511811,0");
        hosaco::xps::PageOptions rotationOptions;
        rotationOptions.mediaWidthMm = 40.0;
        rotationOptions.mediaLengthMm = 40.0;
        rotationOptions.rotationDegrees = 90;
        std::cout << "[LayoutTest] 90-degree rotation\n";
        const auto rotationPdl = hosaco::xps::buildPageJob(rotationProbe, dip40, dip40, rotationOptions);
        require(rotationPdl == "\r\n;PR;PU;PU1600,0;PD0,800;PU;!PG;",
                "90-degree rotation is applied before media clipping");

        // PageMirrorImage defaults to None; MirrorImageWidth is an explicit opt-in.
        const auto mirrorProbe = hosaco::xps::parsePathData("M0,0 L75.5905511811,0");
        hosaco::xps::PageOptions normalOptions;
        normalOptions.mediaWidthMm = 40.0;
        normalOptions.mediaLengthMm = 40.0;
        std::cout << "[LayoutTest] normal origin and scale\n";
        const std::string normalProbePdl = hosaco::xps::buildPageJob(
            mirrorProbe, dip40, dip40, normalOptions);
        require(normalProbePdl == "\r\n;PR;PU;PU0,0;PD800,0;PU;!PG;",
                "PageMirrorImage None preserves normal geometry");
        hosaco::xps::PageOptions mirrorOptions = normalOptions;
        mirrorOptions.mirrorWidth = true;
        std::cout << "[LayoutTest] mirror width\n";
        const std::string mirrorProbePdl = hosaco::xps::buildPageJob(
            mirrorProbe, dip40, dip40, mirrorOptions);
        require(mirrorProbePdl == "\r\n;PR;PU;PU1600,0;PD-800,0;PU;!PG;",
                "MirrorImageWidth reflects coordinates around the selected roll width");

        // XPS applications may serialize an identical vector edge in separate
        // Path elements. Suppress exact retraces at controller-coordinate
        // precision, including reverse-direction copies, but preserve all
        // distinct neighboring edges and route boundaries.
        auto duplicatedLine = hosaco::xps::parsePathData(
            "M0,0 L75.5905511811,0 M75.5905511811,0 L0,0");
        hosaco::xps::PageOptions duplicateOptions;
        duplicateOptions.mediaWidthMm = 40.0;
        duplicateOptions.mediaLengthMm = 40.0;
        const auto deduplicatedLinePdl = hosaco::xps::buildPageJob(
            duplicatedLine, dip40, dip40, duplicateOptions);
        require(deduplicatedLinePdl ==
            "\r\n;PR;PU;PU0,0;PD800,0;PU;!PG;",
            "identical and reversed XPS line segments are emitted only once");

        // Real application exporters may encode the same physical edge with
        // different vertex subdivision. A whole A->C segment must suppress an
        // otherwise identical A->B->C retrace after splitting at B.
        auto resegmentedDuplicateLine = hosaco::xps::parsePathData(
            "M0,0 L75.5905511811,0 M0,0 L37.7952755906,0 75.5905511811,0");
        const auto resegmentedDuplicatePdl = hosaco::xps::buildPageJob(
            resegmentedDuplicateLine, dip40, dip40, duplicateOptions);
        require(resegmentedDuplicatePdl ==
            "\r\n;PR;PU;PU0,0;PD400,0,400,0;PU;!PG;",
            "whole and differently subdivided copies of the same physical line are emitted once");

        // Partial overlap must be cut out without losing the non-overlapped
        // portions of the longer route or joining the route across the gap.
        auto partialOverlapLine = hosaco::xps::parsePathData(
            "M0,0 L113.3858267717,0 M37.7952755906,0 L75.5905511811,0");
        const auto partialOverlapPdl = hosaco::xps::buildPageJob(
            partialOverlapLine, dip40, dip40, duplicateOptions);
        require(partialOverlapPdl ==
            "\r\n;PR;PU;PU0,0;PD400,0,400,0,400,0;PU;!PG;",
            "partially overlapping line is emitted once while preserving both unique ends");

        auto sharedEdgePaths = hosaco::xps::parsePathData(
            "M0,0 L37.7952755906,0 75.5905511811,0 "
            "M75.5905511811,0 L37.7952755906,0 113.3858267717,0");
        const auto sharedEdgePdl = hosaco::xps::buildPageJob(
            sharedEdgePaths, dip40, dip40, duplicateOptions);
        std::cout << "[DedupTest] shared-edge PDL: " << sharedEdgePdl << "\\n";
        require(sharedEdgePdl ==
            "\r\n;PR;PU;PU0,0;PD400,0,400,0;PU0,0;PD400,0;PU;!PG;",
            "shared duplicate segment is suppressed without joining separate route runs");

        auto nearbyDistinctLines = hosaco::xps::parsePathData(
            "M0,0 L75.5905511811,0 M75.5905511811,0.096 L0,0.096");
        const auto nearbyDistinctPdl = hosaco::xps::buildPageJob(
            nearbyDistinctLines, dip40, dip40, duplicateOptions);
        require(nearbyDistinctPdl ==
            "\r\n;PR;PU;PU0,0;PD800,0;PU0,1;PD-800,0;PU;!PG;",
            "distinct lines one controller unit apart are preserved as separate physical strokes");

        // GDI WidenPath/FillPath can represent one thin stroked line as a
        // filled-only closed quadrilateral. Only this semantic/style-marked,
        // narrow and elongated geometry should become one plotter centerline.
        const double dipPerMm = 96.0 / 25.4;
        const auto toDip = [dipPerMm](double valueMm) { return valueMm * dipPerMm; };
        const double pageWidth100mmDip = toDip(100.0);
        const double pageLength50mmDip = toDip(50.0);
        hosaco::xps::PageOptions stripOptions;
        stripOptions.mediaWidthMm = 100.0;
        stripOptions.mediaLengthMm = 50.0;

        Figure filledHorizontalStrip;
        filledHorizontalStrip.closed = true;
        filledHorizontalStrip.filledOnly = true;
        filledHorizontalStrip.points = {
            {toDip(10.0), toDip(9.83)},
            {toDip(10.0), toDip(10.17)},
            {toDip(30.0), toDip(10.17)},
            {toDip(30.0), toDip(9.83)},
            {toDip(10.0), toDip(9.83)}
        };
        const auto filledStripPdl = hosaco::xps::buildPageJob(
            {filledHorizontalStrip}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(filledStripPdl == "\r\n;PR;PU;PU400,400;PD800,0;PU;!PG;",
                "filled-only 0.34 mm horizontal outline converts to one centerline");

        auto strokedHorizontalStrip = filledHorizontalStrip;
        strokedHorizontalStrip.filledOnly = false;
        const auto strokedStripPdl = hosaco::xps::buildPageJob(
            {strokedHorizontalStrip}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(countPenDownSegments(strokedStripPdl) == 4,
                "same thin quadrilateral remains an outline when it is a normal Stroke path");

        Figure filledDiagonalStrip;
        filledDiagonalStrip.closed = true;
        filledDiagonalStrip.filledOnly = true;
        const double normalX = -0.4472135954999579 * 0.17;
        const double normalY =  0.8944271909999159 * 0.17;
        const double startX = 10.0;
        const double startY = 10.0;
        const double endX = 30.0;
        const double endY = 20.0;
        filledDiagonalStrip.points = {
            {toDip(startX - normalX), toDip(startY - normalY)},
            {toDip(startX + normalX), toDip(startY + normalY)},
            {toDip(endX + normalX), toDip(endY + normalY)},
            {toDip(endX - normalX), toDip(endY - normalY)},
            {toDip(startX - normalX), toDip(startY - normalY)}
        };
        const auto filledDiagonalPdl = hosaco::xps::buildPageJob(
            {filledDiagonalStrip}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(filledDiagonalPdl == "\r\n;PR;PU;PU400,400;PD800,400;PU;!PG;",
                "filled-only diagonal stroke outline converts to its sloped centerline");

        // FreeHand/older GDI polyline strokes can be widened to a six-sided
        // fill-only outline with bevelled end caps and a split join. This exact
        // device-space shape was measured in the user's 959-byte FreeHand job:
        // a 13-unit stroke around two adjoining ~720-unit side segments.
        Figure filledBevelledPolylineStrip;
        filledBevelledPolylineStrip.closed = true;
        filledBevelledPolylineStrip.filledOnly = true;
        const auto fromDevice = [&toDip](double x, double y) {
            return Point{toDip(x / 40.0), toDip(y / 40.0)};
        };
        filledBevelledPolylineStrip.points = {
            fromDevice(400.0, 1600.0),
            fromDevice(412.0, 1605.0),
            fromDevice(600.0, 910.0),
            fromDevice(790.0, 215.0),
            fromDevice(778.0, 210.0),
            fromDevice(588.0, 904.0),
            fromDevice(400.0, 1600.0)
        };
        const auto bevelledPolylinePdl = hosaco::xps::buildPageJob(
            {filledBevelledPolylineStrip}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(bevelledPolylinePdl ==
                    "\r\n;PR;PU;PU406,1603;PD188,-696,190,-694;PU;!PG;",
                "filled-only six-sided bevelled 0.34 mm FreeHand polyline outline converts to its two-segment centerline");

        // Replay all seven narrow closed strips measured from the user's
        // actual 959-byte FreeHand HP-GL capture: four edges of the square and
        // three diagonal strokes. Start with unclassified geometry, then run
        // the same per-PathFigure Fill/Stroke classifier used by the XPS filter.
        const auto makeCapturedFreeHandStrip =
            [&fromDevice](std::initializer_list<Point> devicePoints) {
                Figure strip;
                strip.closed = true;
                strip.filledOnly = false;
                for (const auto& point : devicePoints)
                    strip.points.push_back(fromDevice(point.x, point.y));
                return strip;
            };
        const std::vector<Figure> capturedFreeHandStrips = {
            makeCapturedFreeHandStrip({
                {2352,2064}, {3405,2064}, {3405,2078}, {2352,2078}, {2352,2064}}),
            makeCapturedFreeHandStrip({
                {3399,2071}, {3412,2071}, {3412,3123}, {3399,3123}, {3399,2071}}),
            makeCapturedFreeHandStrip({
                {2352,3116}, {3405,3116}, {3405,3129}, {2352,3129}, {2352,3116}}),
            makeCapturedFreeHandStrip({
                {2345,2071}, {2359,2071}, {2359,3123}, {2345,3123}, {2345,2071}}),
            makeCapturedFreeHandStrip({
                {1676,916}, {1673,930}, {2784,1173}, {2787,1160}, {1676,916}}),
            makeCapturedFreeHandStrip({
                {2780,1162}, {2789,1172}, {3295,776}, {3287,765}, {2780,1162}}),
            makeCapturedFreeHandStrip({
                {3297,767}, {3287,776}, {4228,1717}, {4238,1709}, {3297,767}})
        };
        hosaco::xps::PageOptions capturedFreeHandOptions;
        capturedFreeHandOptions.mediaWidthMm = 120.0;
        capturedFreeHandOptions.mediaLengthMm = 100.0;
        const double capturedPageWidthDip = toDip(120.0);
        const double capturedPageLengthDip = toDip(100.0);
        auto capturedFilledStrips = capturedFreeHandStrips;
        hosaco::xps::applyPathFillSemantics(
            capturedFilledStrips, true, false, std::vector<bool>(capturedFilledStrips.size(), true));
        const auto capturedFreeHandPdl = hosaco::xps::buildPageJob(
            capturedFilledStrips, capturedPageWidthDip, capturedPageLengthDip,
            capturedFreeHandOptions);
        require(countPenDownSegments(capturedFreeHandPdl) == 7,
                "seven real FreeHand strip figures classified as Fill-only reduce to seven centerline strokes");

        auto mixedCapturedStrips = capturedFreeHandStrips;
        hosaco::xps::applyPathFillSemantics(
            mixedCapturedStrips, true, false,
            std::vector<bool>{true, true, true, true, true, true, false});
        const auto mixedCapturedPdl = hosaco::xps::buildPageJob(
            mixedCapturedStrips, capturedPageWidthDip, capturedPageLengthDip,
            capturedFreeHandOptions);
        const auto mixedCapturedSegmentCount = countPenDownSegments(mixedCapturedPdl);
        if (mixedCapturedSegmentCount != 6) {
            std::cerr << "[FreeHandMixedFill] expected 6 visible centerline strokes; actual="
                      << mixedCapturedSegmentCount << "; PDL=" << mixedCapturedPdl << "\\n";
        }
        require(mixedCapturedSegmentCount == 6,
                "one unfilled FreeHand subfigure is omitted while the other six filled strips reduce to centerlines");

        auto strokedCapturedStrips = capturedFreeHandStrips;
        hosaco::xps::applyPathFillSemantics(
            strokedCapturedStrips, true, true,
            std::vector<bool>{true, true, true, true, true, true, false});
        const auto strokedCapturedPdl = hosaco::xps::buildPageJob(
            strokedCapturedStrips, capturedPageWidthDip, capturedPageLengthDip,
            capturedFreeHandOptions);
        require(countPenDownSegments(strokedCapturedPdl) == 28,
                "when the XPS Path has Stroke, all seven figures remain visible and retain their normal centerline/outline semantics");

        const auto unclassifiedFreeHandPdl = hosaco::xps::buildPageJob(
            capturedFreeHandStrips, capturedPageWidthDip, capturedPageLengthDip,
            capturedFreeHandOptions);
        require(countPenDownSegments(unclassifiedFreeHandPdl) == 28,
                "real FreeHand strip geometry remains an outline until XPS Fill-only semantics are confirmed");

        std::vector<Figure> invisibleFreeHandFigures{capturedFreeHandStrips.front()};
        hosaco::xps::applyPathFillSemantics(
            invisibleFreeHandFigures, false, false, std::vector<bool>{false});
        const auto invisiblePathPdl = hosaco::xps::buildPageJob(
            invisibleFreeHandFigures, capturedPageWidthDip, capturedPageLengthDip,
            capturedFreeHandOptions);
        require(invisiblePathPdl.empty(),
                "XPS subfigure with no Fill and no Stroke generates no HP-GL or pen movement");

        Figure normalFilledRectangle;
        normalFilledRectangle.closed = true;
        normalFilledRectangle.filledOnly = true;
        normalFilledRectangle.points = {
            {toDip(10.0), toDip(10.0)},
            {toDip(15.0), toDip(10.0)},
            {toDip(15.0), toDip(15.0)},
            {toDip(10.0), toDip(15.0)},
            {toDip(10.0), toDip(10.0)}
        };
        const auto normalFilledRectanglePdl = hosaco::xps::buildPageJob(
            {normalFilledRectangle}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(countPenDownSegments(normalFilledRectanglePdl) == 4,
                "normal filled rectangle is not collapsed to a centerline");

        Figure thickFilledStrip = filledHorizontalStrip;
        thickFilledStrip.points = {
            {toDip(10.0), toDip(9.6)},
            {toDip(10.0), toDip(10.4)},
            {toDip(30.0), toDip(10.4)},
            {toDip(30.0), toDip(9.6)},
            {toDip(10.0), toDip(9.6)}
        };
        const auto thickFilledPdl = hosaco::xps::buildPageJob(
            {thickFilledStrip}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(countPenDownSegments(thickFilledPdl) == 4,
                "filled quadrilateral wider than the measured stroke range remains an outline");

        // XPS Path.Fill semantics are per PathFigure: an unfilled subfigure must
        // not disable centerline recognition for other filled subfigures in the
        // same Path element. Path.Stroke still prevents fill-only normalization.
        std::vector<Figure> mixedFillFigures(3);
        hosaco::xps::applyPathFillSemantics(
            mixedFillFigures, true, false, std::vector<bool>{true, false, true});
        require(mixedFillFigures[0].visible && mixedFillFigures[0].filledOnly &&
                !mixedFillFigures[1].visible && !mixedFillFigures[1].filledOnly &&
                mixedFillFigures[2].visible && mixedFillFigures[2].filledOnly,
                "unfilled XPS PathFigure is omitted while filled subfigures remain independently renderable");
        hosaco::xps::applyPathFillSemantics(
            mixedFillFigures, true, true, std::vector<bool>{true, false, true});
        require(mixedFillFigures[0].visible && !mixedFillFigures[0].filledOnly &&
                mixedFillFigures[1].visible && !mixedFillFigures[1].filledOnly &&
                mixedFillFigures[2].visible && !mixedFillFigures[2].filledOnly,
                "a Path with both Fill and Stroke renders all stroked figures without fill-only normalization");
        hosaco::xps::applyPathFillSemantics(
            mixedFillFigures, false, false, std::vector<bool>{true, false, true});
        require(!mixedFillFigures[0].visible && !mixedFillFigures[1].visible &&
                !mixedFillFigures[2].visible,
                "a PathFigure with neither Fill nor Stroke is invisible to the plotter");
        bool fillFlagMismatchRejected = false;
        try {
            hosaco::xps::applyPathFillSemantics(
                mixedFillFigures, true, false, std::vector<bool>{true});
        } catch (const std::invalid_argument&) {
            fillFlagMismatchRejected = true;
        }
        require(fillFlagMismatchRejected,
                "mismatched XPS PathFigure fill metadata is rejected rather than misapplied");

        // Fill implicitly closes an XPS PathFigure even when IsClosed=false.
        // The captured FreeHand outline ends one stroke-width away from its
        // start, so this exercises the implicit end-cap edge measured in the PRN.
        Figure openFilledBevelledPolyline = filledBevelledPolylineStrip;
        openFilledBevelledPolyline.points.pop_back();
        openFilledBevelledPolyline.closed = false;
        const auto openBevelledPolylinePdl = hosaco::xps::buildPageJob(
            {openFilledBevelledPolyline}, pageWidth100mmDip, pageLength50mmDip, stripOptions);
        require(openBevelledPolylinePdl ==
                    "\r\n;PR;PU;PU406,1603;PD188,-696,190,-694;PU;!PG;",
                "open fill-only FreeHand bevelled outline uses its implicit closing edge to recover the centerline");

        // Exact 13-Path FixedPage captured from FreeHand on the user's Windows 11 PC
        // (Job-00003.SPL and Job-00005.SPL, installed V1.6.2 driver). The source has
        // one stroked circle, four square edge strips, four square corner join patches
        // and four diagonal strips. The current converter must output one circle,
        // four square centerlines and four diagonal centerlines, without join loops.
        std::vector<Figure> capturedFreeHandXps;
        auto appendCapturedXpsPath = [&](const std::string& data, bool hasFill,
                                         bool hasStroke, const Matrix* transform) {
            auto pathFigures = hosaco::xps::parsePathData(data);
            if (transform)
                pathFigures = hosaco::xps::applyTransform(pathFigures, *transform);
            hosaco::xps::applyPathFillSemantics(pathFigures, hasFill, hasStroke);
            capturedFreeHandXps.insert(
                capturedFreeHandXps.end(), pathFigures.begin(), pathFigures.end());
        };
        const Matrix capturedCircleTransform =
            Matrix::parse("1,0,0,1,307.2,270.48");
        appendCapturedXpsPath(
            "F1 M 0,0 C 0,-31.23 -25.35,-56.56 -56.64,-56.56 "
            "-87.93,-56.56 -113.28,-31.23 -113.28,0 "
            "-113.28,31.23 -87.93,56.56 -56.64,56.56 "
            "-25.35,56.56 0,31.23 0,0 z",
            false, true, &capturedCircleTransform);
        appendCapturedXpsPath(
            "F1 M 152.96,157.76 L 266.4,157.76 266.4,159.04 152.96,159.04 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 265.76,158.4 L 267.04,158.4 267.04,271.84 265.76,271.84 z",
            true, false, nullptr);
        const std::string capturedTopRightJoin =
            "F1 M 266.4,157.76 L 267.04,157.76 267.04,158.4 "
            "265.76,158.4 266.4,159.04 266.4,157.76 z";
        appendCapturedXpsPath(capturedTopRightJoin, true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 152.96,271.2 L 266.4,271.2 266.4,272.48 152.96,272.48 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 267.04,271.84 L 267.04,272.48 266.4,272.48 "
            "266.4,271.2 265.76,271.84 267.04,271.84 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 152.32,158.4 L 153.6,158.4 153.6,271.84 152.32,271.84 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 152.96,272.48 L 152.32,272.48 152.32,271.84 "
            "153.6,271.84 152.96,271.2 152.96,272.48 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 152.32,158.4 L 152.32,157.76 152.96,157.76 "
            "152.96,159.04 153.6,158.4 152.32,158.4 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 90.24,198.72 L 91.04,199.68 190.88,99.84 "
            "190.08,98.88 90.24,198.72 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 194.4,97.44 L 193.44,98.24 301.76,206.56 "
            "302.72,205.76 194.4,97.44 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 300,202.56 L 301.12,202.88 318.56,108.48 "
            "317.44,108.16 300,202.56 z",
            true, false, nullptr);
        appendCapturedXpsPath(
            "F1 M 320.64,106.4 L 319.52,107.04 346.08,153.12 "
            "347.2,152.48 320.64,106.4 z",
            true, false, nullptr);

        require(capturedFreeHandXps.size() == 13,
                "the exact captured FreeHand XPS fixture contains all 13 Path geometries");
        hosaco::xps::PageOptions capturedXpsOptions;
        capturedXpsOptions.mediaWidthMm = 610.0;
        capturedXpsOptions.mediaLengthMm = 1000.0;
        const auto capturedXpsPdl = hosaco::xps::buildPageJob(
            capturedFreeHandXps, 816.0, 1056.0, capturedXpsOptions);
        const auto capturedXpsSegmentCount = countPenDownSegments(capturedXpsPdl);
        if (capturedXpsSegmentCount != 72) {
            std::cerr << "[CapturedFreeHandXps] expected=72 actual="
                      << capturedXpsSegmentCount << " PDL=" << capturedXpsPdl << "\\n";
        }
        require(capturedXpsSegmentCount == 72,
                "the captured FreeHand XPS emits 64 circle segments plus eight centerline strokes, without four corner-join loops");

        // The same captured artwork must preserve the recovered strokes when a
        // Letter-sized source page is fitted onto the user's 63x100 mm roll.
        // Fit-to-sheet scales the page to roughly 29.2%; classifying the widened
        // strips after that scale would incorrectly shrink their 0.34 mm caps
        // below the classifier's device-width range and redraw outline edges.
        auto fitTo63x100Options = capturedXpsOptions;
        fitTo63x100Options.mediaWidthMm = 63.0;
        fitTo63x100Options.mediaLengthMm = 100.0;
        fitTo63x100Options.placementMode = 2;
        const auto fitTo63x100Pdl = hosaco::xps::buildPageJob(
            capturedFreeHandXps, 816.0, 1056.0, fitTo63x100Options);
        const auto fitTo63x100Segments = countPenDownSegments(fitTo63x100Pdl);
        if (fitTo63x100Segments != 72) {
            std::cerr << "[CapturedFreeHandXpsFit63x100] expected=72 actual="
                      << fitTo63x100Segments << " PDL=" << fitTo63x100Pdl << "\\n";
        }
        require(fitTo63x100Segments == 72,
                "Fit-to-sheet preserves the 64-segment circle and eight FreeHand centerlines without corner-join loops");

        // A short test page on a long 123x4567 mm roll must use Start edge.
        // Fitting a short page to the full roll would center it thousands of
        // millimetres from the head stop and is not appropriate for this test.
        Figure longRollStartLine;
        longRollStartLine.points = {
            {toDip(10.0), toDip(10.0)},
            {toDip(20.0), toDip(10.0)}
        };
        auto longRollStartOptions = fitTo63x100Options;
        longRollStartOptions.mediaWidthMm = 123.0;
        longRollStartOptions.mediaLengthMm = 4567.0;
        longRollStartOptions.placementMode = 0;
        const auto longRollStartPdl = hosaco::xps::buildPageJob(
            {longRollStartLine}, toDip(123.0), toDip(100.0), longRollStartOptions);
        require(longRollStartPdl.find("PU400,400;PD400,0;") != std::string::npos,
                "short-page test on a 123x4567 mm roll starts at head-stop origin, not at the middle of the long roll");

        // A small five-vertex filled polygon by itself is legitimate artwork:
        // it must not be discarded merely because its dimensions resemble a join patch.
        std::vector<Figure> standaloneJoinShape;
        auto standaloneJoinFigures = hosaco::xps::parsePathData(capturedTopRightJoin);
        hosaco::xps::applyPathFillSemantics(standaloneJoinFigures, true, false);
        standaloneJoinShape.insert(standaloneJoinShape.end(),
            standaloneJoinFigures.begin(), standaloneJoinFigures.end());
        const auto standaloneJoinPdl = hosaco::xps::buildPageJob(
            standaloneJoinShape, 816.0, 1056.0, capturedXpsOptions);
        require(countPenDownSegments(standaloneJoinPdl) == 5,
                "a standalone small filled five-vertex polygon is preserved when no adjoining recovered centerlines exist");

        // Oversized vector paths must fail closed instead of exhausting the print-filter process.
        std::string oversizedPath = "M0,0";
        for (size_t i = 1; i <= 250000; ++i) {
            oversizedPath += " L";
            oversizedPath += std::to_string(i);
            oversizedPath += ",0";
        }
        bool pointLimitRejected = false;
        try {
            (void)hosaco::xps::parsePathData(oversizedPath);
        } catch (const std::length_error&) {
            pointLimitRejected = true;
        }
        require(pointLimitRejected, "oversized path point limit");

        std::cout << "PASS: XPS path, Arc, clip, and embedded-font resource helper tests.\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "FAIL: " << e.what() << "\n";
        return 1;
    }
}
