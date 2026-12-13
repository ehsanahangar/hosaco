#include "HosacoProtocol.hpp"
#include <cmath>
#include <limits>
#include <stdexcept>
#include <sstream>

namespace hosaco {

JobBuilder::JobBuilder(double unitsPerMm, OriginMode originMode)
    : scale_(unitsPerMm), originMode_(originMode) {
    if (!std::isfinite(scale_) || scale_ <= 0.0 || scale_ > 100000.0)
        throw std::invalid_argument("unitsPerMm must be finite and positive");
}

std::int32_t JobBuilder::coord(double mm) const {
    if (!std::isfinite(mm)) throw std::invalid_argument("coordinate is not finite");
    const double raw = std::round(mm * scale_);
    if (raw < static_cast<double>(std::numeric_limits<std::int32_t>::min()) ||
        raw > static_cast<double>(std::numeric_limits<std::int32_t>::max()))
        throw std::out_of_range("coordinate exceeds controller integer range");
    return static_cast<std::int32_t>(raw);
}

std::int32_t JobBuilder::relativeCoord(std::int32_t target, std::int32_t current) const {
    const std::int64_t delta = static_cast<std::int64_t>(target) - current;
    if (delta < static_cast<std::int64_t>(std::numeric_limits<std::int32_t>::min()) ||
        delta > static_cast<std::int64_t>(std::numeric_limits<std::int32_t>::max()))
        throw std::out_of_range("relative coordinate exceeds controller integer range");
    return static_cast<std::int32_t>(delta);
}

std::string JobBuilder::pair(std::int32_t x, std::int32_t y) {
    return std::to_string(x) + "," + std::to_string(y);
}

void JobBuilder::begin() {
    // The XPS driver defaults to the operator-set current-head origin. In this
    // mode PR selects relative coordinates; do not initialize the controller
    // or return to an absolute (0,0) at job completion.
    if (begun_) throw std::logic_error("job already started");
    begun_ = true;
    currentX_ = 0;
    currentY_ = 0;
    output_ = originMode_ == OriginMode::CurrentHeadRelative
        ? "\r\n;PR;PU"
        : "\r\n;IN;PA0,0";
}

void JobBuilder::moveTo(PointMm p) {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    const auto x = coord(p.x);
    const auto y = coord(p.y);
    const auto commandX = originMode_ == OriginMode::CurrentHeadRelative
        ? relativeCoord(x, currentX_) : x;
    const auto commandY = originMode_ == OriginMode::CurrentHeadRelative
        ? relativeCoord(y, currentY_) : y;
    output_ += ";PU" + pair(commandX, commandY);
    currentX_ = x;
    currentY_ = y;
    penDown_ = false;
    penDownCommandLength_ = 0;
}

void JobBuilder::lineTo(PointMm p) {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    const auto x = coord(p.x);
    const auto y = coord(p.y);
    const auto commandX = originMode_ == OriginMode::CurrentHeadRelative
        ? relativeCoord(x, currentX_) : x;
    const auto commandY = originMode_ == OriginMode::CurrentHeadRelative
        ? relativeCoord(y, currentY_) : y;
    const std::string coordinates = pair(commandX, commandY);
    if (!penDown_ ||
        penDownCommandLength_ + 1u + coordinates.size() > kMaxPenDownCommandLength) {
        // Keep the pen down while starting a new, bounded HP-GL PD command.
        // Some legacy serial plotter controllers have small per-command input
        // buffers; a long polyline (for example a FreeHand circle) must not be
        // sent as one unbounded PD parameter list.
        output_ += ";PD" + coordinates;
        penDownCommandLength_ = 2u + coordinates.size();
        penDown_ = true;
    } else {
        output_ += "," + coordinates;
        penDownCommandLength_ += 1u + coordinates.size();
    }
    currentX_ = x;
    currentY_ = y;
}

void JobBuilder::end() {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    output_ += originMode_ == OriginMode::CurrentHeadRelative
        ? ";PU;!PG;"
        : ";PU0,0;!PG;";
    penDown_ = false;
    ended_ = true;
}

const std::string& JobBuilder::command() const noexcept { return output_; }

std::string makeSquareTest(double xMm, double yMm, double sideMm, double unitsPerMm) {
    if (!std::isfinite(sideMm) || sideMm <= 0.0)
        throw std::invalid_argument("sideMm must be positive");
    JobBuilder job(unitsPerMm);
    job.begin();
    job.moveTo({xMm, yMm});
    job.lineTo({xMm + sideMm, yMm});
    job.lineTo({xMm + sideMm, yMm + sideMm});
    job.lineTo({xMm, yMm + sideMm});
    job.lineTo({xMm, yMm});
    job.end();
    return job.command();
}

} // namespace hosaco
