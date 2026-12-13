#pragma once
#include <cstdint>
#include <string>
#include <vector>

namespace hosaco {

enum class OriginMode {
    AbsoluteMedia,
    CurrentHeadRelative
};

struct PointMm {
    double x;
    double y;
};

class JobBuilder {
public:
    explicit JobBuilder(double unitsPerMm = 40.0,
                        OriginMode originMode = OriginMode::AbsoluteMedia);
    void begin();
    void moveTo(PointMm p);   // pen up
    void lineTo(PointMm p);   // pen down
    void end();
    const std::string& command() const noexcept;

private:
    std::int32_t coord(double mm) const;
    std::int32_t relativeCoord(std::int32_t target, std::int32_t current) const;
    static std::string pair(std::int32_t x, std::int32_t y);
    static constexpr std::size_t kMaxPenDownCommandLength = 80;
    double scale_;
    OriginMode originMode_;
    std::int32_t currentX_ = 0;
    std::int32_t currentY_ = 0;
    std::size_t penDownCommandLength_ = 0;
    bool begun_ = false;
    bool ended_ = false;
    bool penDown_ = false;
    std::string output_;
};

std::string makeSquareTest(double xMm = 25.0, double yMm = 25.0,
                           double sideMm = 40.0, double unitsPerMm = 40.0);

} // namespace hosaco
