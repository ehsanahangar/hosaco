#include "HosacoProtocol.hpp"
#include <cmath>
#include <limits>
#include <stdexcept>
#include <sstream>

namespace hosaco {

JobBuilder::JobBuilder(double unitsPerMm) : scale_(unitsPerMm) {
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

std::string JobBuilder::pair(std::int32_t x, std::int32_t y) {
    return std::to_string(x) + "," + std::to_string(y);
}

void JobBuilder::begin() {
    if (begun_) throw std::logic_error("job already started");
    begun_ = true;
    output_ = "\r\n;IN;PA0,0";
}

void JobBuilder::moveTo(PointMm p) {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    const auto x = coord(p.x);
    const auto y = coord(p.y);
    output_ += ";PU" + pair(x, y);
    penDown_ = false;
}

void JobBuilder::lineTo(PointMm p) {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    const auto x = coord(p.x);
    const auto y = coord(p.y);
    if (!penDown_) {
        output_ += ";PD" + pair(x, y);
        penDown_ = true;
    } else {
        output_ += "," + pair(x, y);
    }
}

void JobBuilder::end() {
    if (!begun_ || ended_) throw std::logic_error("job is not active");
    output_ += ";PU0,0;!PG;";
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
