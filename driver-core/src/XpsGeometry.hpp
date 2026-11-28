#pragma once
#include <string>
#include <vector>

namespace hosaco::xps {

struct Point {
    double x{};
    double y{};
};

struct Matrix {
    // XPS affine transform: x' = m11*x + m21*y + dx; y' = m12*x + m22*y + dy.
    double m11{1}, m12{0}, m21{0}, m22{1}, dx{0}, dy{0};
    Point apply(Point p) const noexcept;
    static Matrix parse(const std::string& text);
};

struct Figure {
    std::vector<Point> points;
    bool closed{false};
};

std::vector<Figure> parsePathData(const std::string& data, double toleranceDip = 0.25);
std::vector<Figure> applyTransform(const std::vector<Figure>& figures, const Matrix& matrix);
std::vector<Figure> clipFigures(const std::vector<Figure>& figures,
                                double xmin, double ymin, double xmax, double ymax);

} // namespace hosaco::xps
