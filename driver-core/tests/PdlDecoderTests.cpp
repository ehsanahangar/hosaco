#include "HosacoPdlDecoder.hpp"
#include "HosacoProtocol.hpp"

#include <cmath>
#include <iostream>
#include <string>

namespace {

bool closeTo(double left, double right) {
    return std::abs(left - right) < 0.0001;
}

int fail(const std::string& message) {
    std::cerr << "PdlDecoderTests FAILED: " << message << "\n";
    return 1;
}

} // namespace

int main() {
    hosaco::JobBuilder job(40.0, hosaco::OriginMode::CurrentHeadRelative);
    job.begin();
    job.moveTo({10.0, 20.0});
    job.lineTo({300.0, 20.0});
    job.lineTo({300.0, 400.0});
    job.end();

    const auto preview = hosaco::decodePdlPreview(job.command(), 40.0);
    if (!preview.completed) return fail("completed JobBuilder stream was not recognised");
    if (!preview.relativeCoordinates) return fail("PR mode was not reported");
    if (preview.segments.size() != 3) return fail("expected one move and two draw segments");
    if (preview.segments[0].penDown) return fail("initial PU move was decoded as drawing");
    if (!preview.segments[1].penDown || !preview.segments[2].penDown)
        return fail("PD line segments were not decoded as drawing");
    if (!preview.bounds.valid || !closeTo(preview.bounds.minX, 0.0) ||
        !closeTo(preview.bounds.minY, 0.0) || !closeTo(preview.bounds.maxX, 300.0) ||
        !closeTo(preview.bounds.maxY, 400.0))
        return fail("decoded bounding box does not preserve 300 x 400 mm X/Y geometry");
    if (!preview.warnings.empty()) return fail("valid JobBuilder stream produced warnings");

    const auto malformed = hosaco::decodePdlPreview(";PR;PD120,broken;ZZ1,2;", 40.0);
    if (malformed.warnings.size() < 3)
        return fail("invalid coordinates, unsupported command and missing terminator must warn");

    const auto absolute = hosaco::decodePdlPreview(";IN;PA0,0;PU40,80;PD120,160;!PG;", 40.0);
    if (!absolute.completed || absolute.relativeCoordinates || absolute.segments.size() != 3)
        return fail("absolute PA stream was decoded incorrectly");
    if (!closeTo(absolute.bounds.maxX, 3.0) || !closeTo(absolute.bounds.maxY, 4.0))
        return fail("absolute coordinate scaling is incorrect");

    std::cout << "PASS: safe HC630 PDL preview decoding, X/Y bounds and warnings are verified.\n";
    return 0;
}
