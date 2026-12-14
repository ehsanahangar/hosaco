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
    // False when this XPS PathFigure has neither an enabled Fill nor Stroke.
    // Invisible figures must never become HP-GL pen movements.
    bool visible{true};
    // True only when the XPS Path has a Fill but no Stroke and its PathFigure
    // content is filled. This lets the plotter converter distinguish a filled
    // narrow stroke outline from a normal stroked path or an ordinary rectangle.
    bool filledOnly{false};
};

struct Rect {
    double xmin{};
    double ymin{};
    double xmax{};
    double ymax{};
};

std::vector<Figure> parsePathData(const std::string& data, double toleranceDip = 0.25);
std::vector<Figure> applyTransform(const std::vector<Figure>& figures, const Matrix& matrix);

// Applies XPS Path.Fill/Path.Stroke and per-PathFigure IsFilled semantics.
// An empty figureFilled list means all figures use the XPS default IsFilled=true.
void applyPathFillSemantics(std::vector<Figure>& figures, bool hasFill, bool hasStroke,
                            const std::vector<bool>& figureFilled = {});

// XPS Canvas.Clip and Path.Clip support is intentionally limited to explicit
// axis-aligned rectangles that remain axis-aligned after the effective transform.
// Unsupported/non-rectangular clips are rejected rather than ignored.
bool parseAxisAlignedRectClip(const std::string& data, Rect& rect);
bool transformAxisAlignedRect(const Rect& input, const Matrix& matrix, Rect& output);
bool applyAxisAlignedRectClip(std::vector<Figure>& figures,
                              const std::string& clipPathData,
                              const Matrix& effectiveTransform);

std::vector<Figure> clipFigures(const std::vector<Figure>& figures,
                                double xmin, double ymin, double xmax, double ymax);

} // namespace hosaco::xps
