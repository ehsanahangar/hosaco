#pragma once
#include <cstdint>
#include <string>
#include <vector>

namespace hosaco {

struct PointMm {
    double x;
    double y;
};

class JobBuilder {
public:
    explicit JobBuilder(double unitsPerMm = 40.0);
    void begin();
    void moveTo(PointMm p);   // pen up
    void lineTo(PointMm p);   // pen down
    void end();
    const std::string& command() const noexcept;

private:
    std::int32_t coord(double mm) const;
    static std::string pair(std::int32_t x, std::int32_t y);
    double scale_;
    bool begun_ = false;
    bool ended_ = false;
    bool penDown_ = false;
    std::string output_;
};

std::string makeSquareTest(double xMm = 25.0, double yMm = 25.0,
                           double sideMm = 40.0, double unitsPerMm = 40.0);

} // namespace hosaco
