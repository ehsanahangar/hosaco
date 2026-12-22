#include "XpsGeometry.hpp"
#include <algorithm>
#include <cmath>
#include <cctype>
#include <cstdlib>
#include <stdexcept>
#include <limits>
#include <utility>

namespace hosaco::xps {
namespace {
constexpr double kPi = 3.14159265358979323846;
constexpr double kEps = 1e-10;

constexpr size_t kMaxTokensPerPath = 1000000;
constexpr size_t kMaxFlattenedPointsPerPath = 250000;
constexpr size_t kMaxFiguresPerPath = 100000;

struct Token {
    bool command{};
    char cmd{};
    double number{};
};

std::vector<Token> tokenize(const std::string& s) {
    std::vector<Token> out;
    size_t i = 0;
    while (i < s.size()) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        if (std::isspace(c) || c == ',') { ++i; continue; }
        if (std::isalpha(c)) {
            if (out.size() >= kMaxTokensPerPath) throw std::length_error("XPS path contains too many tokens");
            out.push_back(Token{true, static_cast<char>(c), 0.0});
            ++i;
            continue;
        }
        char* end = nullptr;
        const double value = std::strtod(s.c_str() + i, &end);
        if (end == s.c_str() + i || !std::isfinite(value))
            throw std::invalid_argument("Invalid XPS path token near: " + s.substr(i, 24));
        i = static_cast<size_t>(end - s.c_str());
        if (out.size() >= kMaxTokensPerPath) throw std::length_error("XPS path contains too many tokens");
        out.push_back(Token{false, 0, value});
    }
    return out;
}

bool isCommand(const Token& t) { return t.command; }

Point add(Point a, Point b) { return {a.x + b.x, a.y + b.y}; }
Point sub(Point a, Point b) { return {a.x - b.x, a.y - b.y}; }
Point mul(Point a, double k) { return {a.x * k, a.y * k}; }
double distance(Point a, Point b) { return std::hypot(a.x - b.x, a.y - b.y); }

double pointLineDistance(Point p, Point a, Point b) {
    const Point d = sub(b, a);
    const double len = std::hypot(d.x, d.y);
    if (len < kEps) return distance(p, a);
    return std::abs(d.x * (a.y - p.y) - (a.x - p.x) * d.y) / len;
}

void appendUnique(std::vector<Point>& points, Point p, size_t& pointBudget) {
    if (points.empty() || distance(points.back(), p) > 1e-7) {
        if (pointBudget >= kMaxFlattenedPointsPerPath)
            throw std::length_error("XPS path exceeds the flattened point limit");
        points.push_back(p);
        ++pointBudget;
    }
}

void flattenCubic(Point p0, Point p1, Point p2, Point p3,
                  double tolerance, int depth, std::vector<Point>& out, size_t& pointBudget) {
    const double flatness = std::max(pointLineDistance(p1, p0, p3), pointLineDistance(p2, p0, p3));
    if (flatness <= tolerance || depth >= 18) {
        appendUnique(out, p3, pointBudget);
        return;
    }
    const Point p01 = mul(add(p0, p1), 0.5);
    const Point p12 = mul(add(p1, p2), 0.5);
    const Point p23 = mul(add(p2, p3), 0.5);
    const Point p012 = mul(add(p01, p12), 0.5);
    const Point p123 = mul(add(p12, p23), 0.5);
    const Point p0123 = mul(add(p012, p123), 0.5);
    flattenCubic(p0, p01, p012, p0123, tolerance, depth + 1, out, pointBudget);
    flattenCubic(p0123, p123, p23, p3, tolerance, depth + 1, out, pointBudget);
}

void flattenQuadratic(Point p0, Point p1, Point p2,
                      double tolerance, int depth, std::vector<Point>& out, size_t& pointBudget) {
    if (pointLineDistance(p1, p0, p2) <= tolerance || depth >= 18) {
        appendUnique(out, p2, pointBudget);
        return;
    }
    const Point p01 = mul(add(p0, p1), 0.5);
    const Point p12 = mul(add(p1, p2), 0.5);
    const Point p012 = mul(add(p01, p12), 0.5);
    flattenQuadratic(p0, p01, p012, tolerance, depth + 1, out, pointBudget);
    flattenQuadratic(p012, p12, p2, tolerance, depth + 1, out, pointBudget);
}

double vectorAngle(double ux, double uy, double vx, double vy) {
    const double dot = ux * vx + uy * vy;
    const double det = ux * vy - uy * vx;
    return std::atan2(det, dot);
}

void flattenArc(Point from, double rx, double ry, double rotationDeg,
                bool largeArc, bool sweep, Point to,
                double tolerance, std::vector<Point>& out, size_t& pointBudget) {
    rx = std::abs(rx); ry = std::abs(ry);
    if (rx < kEps || ry < kEps || distance(from, to) < kEps) {
        appendUnique(out, to, pointBudget);
        return;
    }
    const double phi = rotationDeg * kPi / 180.0;
    const double cosPhi = std::cos(phi), sinPhi = std::sin(phi);
    const double dx2 = (from.x - to.x) / 2.0;
    const double dy2 = (from.y - to.y) / 2.0;
    const double x1p = cosPhi * dx2 + sinPhi * dy2;
    const double y1p = -sinPhi * dx2 + cosPhi * dy2;

    const double lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
    if (lambda > 1.0) {
        const double scale = std::sqrt(lambda);
        rx *= scale; ry *= scale;
    }

    const double rx2 = rx * rx, ry2 = ry * ry;
    const double x1p2 = x1p * x1p, y1p2 = y1p * y1p;
    const double denom = rx2 * y1p2 + ry2 * x1p2;
    const double numer = std::max(0.0, rx2 * ry2 - denom);
    double coef = denom < kEps ? 0.0 : std::sqrt(numer / denom);
    if (largeArc == sweep) coef = -coef;

    const double cxp = coef * (rx * y1p / ry);
    const double cyp = coef * (-ry * x1p / rx);
    const double cx = cosPhi * cxp - sinPhi * cyp + (from.x + to.x) / 2.0;
    const double cy = sinPhi * cxp + cosPhi * cyp + (from.y + to.y) / 2.0;

    const double ux = (x1p - cxp) / rx;
    const double uy = (y1p - cyp) / ry;
    const double vx = (-x1p - cxp) / rx;
    const double vy = (-y1p - cyp) / ry;
    double theta1 = vectorAngle(1.0, 0.0, ux, uy);
    double delta = vectorAngle(ux, uy, vx, vy);
    if (!sweep && delta > 0) delta -= 2.0 * kPi;
    if (sweep && delta < 0) delta += 2.0 * kPi;

    const double rmax = std::max(rx, ry);
    double maxAngle = kPi / 8.0;
    if (tolerance > 0.0 && rmax > tolerance) {
        const double q = std::max(-1.0, std::min(1.0, 1.0 - tolerance / rmax));
        maxAngle = std::min(maxAngle, 2.0 * std::acos(q));
    }
    if (!(maxAngle > 1e-4)) maxAngle = 1e-4;
    const int count = std::max(1, std::min(2048, static_cast<int>(std::ceil(std::abs(delta) / maxAngle))));
    for (int i = 1; i <= count; ++i) {
        const double theta = theta1 + delta * (static_cast<double>(i) / count);
        const double x = cx + cosPhi * rx * std::cos(theta) - sinPhi * ry * std::sin(theta);
        const double y = cy + sinPhi * rx * std::cos(theta) + cosPhi * ry * std::sin(theta);
        appendUnique(out, i == count ? to : Point{x, y}, pointBudget);
    }
}

class Parser {
public:
    Parser(const std::string& text, double tol) : tokens_(tokenize(text)), tolerance_(std::max(tol, 0.001)) {}

    std::vector<Figure> run() {
        while (pos_ < tokens_.size()) {
            if (isCommand(tokens_[pos_])) command_ = tokens_[pos_++].cmd;
            if (!command_) throw std::invalid_argument("XPS path data is missing a command");
            parseOne();
        }
        finishFigure(false);
        return figures_;
    }

private:
    double number() {
        if (pos_ >= tokens_.size() || isCommand(tokens_[pos_]))
            throw std::invalid_argument("XPS path command has too few coordinates");
        return tokens_[pos_++].number;
    }
    bool hasNumber() const { return pos_ < tokens_.size() && !isCommand(tokens_[pos_]); }
    Point point(bool relative) {
        Point p{number(), number()};
        return relative ? add(current_, p) : p;
    }
    void ensureFigure() {
        if (!active_) { appendUnique(currentFigure_.points, current_, pointBudget_); active_ = true; }
    }
    void finishFigure(bool closed) {
        if (active_ && currentFigure_.points.size() > 1) {
            if (figures_.size() >= kMaxFiguresPerPath)
                throw std::length_error("XPS path contains too many figures");
            currentFigure_.closed = closed;
            figures_.push_back(std::move(currentFigure_));
        }
        currentFigure_ = Figure{};
        active_ = false;
    }
    void lineTo(Point p) {
        ensureFigure(); appendUnique(currentFigure_.points, p, pointBudget_); current_ = p;
        lastCubicControlValid_ = false; lastQuadraticControlValid_ = false;
    }
    void parseOne() {
        const bool rel = std::islower(static_cast<unsigned char>(command_)) != 0;
        const char cmd = static_cast<char>(std::toupper(static_cast<unsigned char>(command_)));
        switch (cmd) {
        case 'F': // XPS fill-rule marker; F0 / F1 does not change centerline geometry.
            if (hasNumber()) (void)number();
            command_ = 0;
            break;
        case 'M': {
            if (!hasNumber()) throw std::invalid_argument("Move command without coordinates");
            finishFigure(false);
            current_ = point(rel);
            appendUnique(currentFigure_.points, current_, pointBudget_); active_ = true;
            command_ = rel ? 'l' : 'L';
            lastCubicControlValid_ = lastQuadraticControlValid_ = false;
            break;
        }
        case 'L':
            lineTo(point(rel)); break;
        case 'H': {
            const double x = number();
            Point p{rel ? current_.x + x : x, current_.y};
            lineTo(p); break;
        }
        case 'V': {
            const double y = number();
            Point p{current_.x, rel ? current_.y + y : y};
            lineTo(p); break;
        }
        case 'C': case 'B': {
            ensureFigure();
            Point p1 = point(rel), p2 = point(rel), p3 = point(rel);
            flattenCubic(current_, p1, p2, p3, tolerance_, 0, currentFigure_.points, pointBudget_);
            current_ = p3; lastCubicControl_ = p2; lastCubicControlValid_ = true;
            lastQuadraticControlValid_ = false; break;
        }
        case 'S': {
            ensureFigure();
            Point p1 = lastCubicControlValid_ ? sub(mul(current_, 2.0), lastCubicControl_) : current_;
            Point p2 = point(rel), p3 = point(rel);
            flattenCubic(current_, p1, p2, p3, tolerance_, 0, currentFigure_.points, pointBudget_);
            current_ = p3; lastCubicControl_ = p2; lastCubicControlValid_ = true;
            lastQuadraticControlValid_ = false; break;
        }
        case 'Q': {
            ensureFigure();
            Point p1 = point(rel), p2 = point(rel);
            flattenQuadratic(current_, p1, p2, tolerance_, 0, currentFigure_.points, pointBudget_);
            current_ = p2; lastQuadraticControl_ = p1; lastQuadraticControlValid_ = true;
            lastCubicControlValid_ = false; break;
        }
        case 'T': {
            ensureFigure();
            Point p1 = lastQuadraticControlValid_ ? sub(mul(current_, 2.0), lastQuadraticControl_) : current_;
            Point p2 = point(rel);
            flattenQuadratic(current_, p1, p2, tolerance_, 0, currentFigure_.points, pointBudget_);
            current_ = p2; lastQuadraticControl_ = p1; lastQuadraticControlValid_ = true;
            lastCubicControlValid_ = false; break;
        }
        case 'A': {
            ensureFigure();
            const double rx = number(), ry = number(), rotation = number();
            const double largeArcFlag = number();
            const double sweepFlag = number();
            if ((largeArcFlag != 0.0 && largeArcFlag != 1.0) ||
                (sweepFlag != 0.0 && sweepFlag != 1.0)) {
                throw std::invalid_argument("XPS arc flags must be exactly 0 or 1");
            }
            const bool largeArc = largeArcFlag == 1.0;
            const bool sweep = sweepFlag == 1.0;
            Point p = point(rel);
            flattenArc(current_, rx, ry, rotation, largeArc, sweep, p, tolerance_, currentFigure_.points, pointBudget_);
            current_ = p; lastCubicControlValid_ = lastQuadraticControlValid_ = false;
            break;
        }
        case 'Z':
            if (active_ && currentFigure_.points.size() > 1) {
                const Point first = currentFigure_.points.front();
                appendUnique(currentFigure_.points, first, pointBudget_);
                current_ = first;
                finishFigure(true);
            }
            command_ = 0;
            lastCubicControlValid_ = lastQuadraticControlValid_ = false;
            break;
        default:
            throw std::invalid_argument(std::string("Unsupported XPS path command: ") + command_);
        }
        if (pos_ >= tokens_.size() && command_ != 'Z') return;
        if (pos_ < tokens_.size() && isCommand(tokens_[pos_])) return;
        if (!hasNumber() && command_ != 0) command_ = 0;
    }

    std::vector<Token> tokens_;
    size_t pos_{0};
    char command_{0};
    double tolerance_;
    size_t pointBudget_{0};
    Point current_{};
    Point lastCubicControl_{};
    Point lastQuadraticControl_{};
    bool lastCubicControlValid_{false};
    bool lastQuadraticControlValid_{false};
    bool active_{false};
    Figure currentFigure_;
    std::vector<Figure> figures_;
};

bool clipLine(Point a, Point b, double xmin, double ymin, double xmax, double ymax, Point& c1, Point& c2) {
    const double dx = b.x - a.x, dy = b.y - a.y;
    double u1 = 0.0, u2 = 1.0;
    const double p[4] = {-dx, dx, -dy, dy};
    const double q[4] = {a.x - xmin, xmax - a.x, a.y - ymin, ymax - a.y};
    constexpr double clipTolerance = 1e-7;
    for (int i = 0; i < 4; ++i) {
        if (std::abs(p[i]) < kEps) {
            // Keep geometry that is on a sheet boundary despite insignificant
            // floating-point conversion error from 96-DPI XPS coordinates.
            if (q[i] < -clipTolerance) return false;
            continue;
        }
        const double r = q[i] / p[i];
        if (p[i] < 0.0) { if (r > u2 + clipTolerance) return false; u1 = std::max(u1, r); }
        else { if (r < u1 - clipTolerance) return false; u2 = std::min(u2, r); }
    }
    c1 = {std::clamp(a.x + u1 * dx, xmin, xmax), std::clamp(a.y + u1 * dy, ymin, ymax)};
    c2 = {std::clamp(a.x + u2 * dx, xmin, xmax), std::clamp(a.y + u2 * dy, ymin, ymax)};
    return true;
}
} // namespace

Point Matrix::apply(Point p) const noexcept {
    return {m11 * p.x + m21 * p.y + dx, m12 * p.x + m22 * p.y + dy};
}

Matrix Matrix::parse(const std::string& text) {
    std::string normalized = text;
    for (char& c : normalized) if (c == ',') c = ' ';
    std::vector<double> values;
    const char* p = normalized.c_str();
    while (*p) {
        while (std::isspace(static_cast<unsigned char>(*p))) ++p;
        if (!*p) break;
        char* end = nullptr;
        const double value = std::strtod(p, &end);
        if (end == p || !std::isfinite(value)) throw std::invalid_argument("Invalid XPS RenderTransform");
        values.push_back(value); p = end;
    }
    if (values.size() != 6) throw std::invalid_argument("XPS RenderTransform must contain six numbers");
    return Matrix{values[0], values[1], values[2], values[3], values[4], values[5]};
}

std::vector<Figure> parsePathData(const std::string& data, double toleranceDip) {
    if (data.empty()) return {};
    return Parser(data, toleranceDip).run();
}

std::vector<Figure> applyTransform(const std::vector<Figure>& figures, const Matrix& matrix) {
    auto result = figures;
    for (auto& figure : result) for (auto& point : figure.points) point = matrix.apply(point);
    return result;
}

void applyPathFillSemantics(std::vector<Figure>& figures, bool hasFill, bool hasStroke,
                            const std::vector<bool>& figureFilled) {
    if (!figureFilled.empty() && figureFilled.size() != figures.size())
        throw std::invalid_argument("XPS PathFigure IsFilled flags do not match parsed figures");

    const bool fillOnlyPath = hasFill && !hasStroke;
    for (std::size_t i = 0; i < figures.size(); ++i) {
        const bool isFilled = figureFilled.empty() || figureFilled[i];
        figures[i].visible = hasStroke || (hasFill && isFilled);
        figures[i].filledOnly = fillOnlyPath && isFilled;
    }
}

namespace {
bool nearClipCoordinate(double a, double b) {
    const double scale = std::max({1.0, std::abs(a), std::abs(b)});
    return std::abs(a - b) <= 1e-8 * scale;
}

bool isAxisAlignedEdge(Point a, Point b) {
    const bool sameX = nearClipCoordinate(a.x, b.x);
    const bool sameY = nearClipCoordinate(a.y, b.y);
    return sameX != sameY;
}

bool hasFourRectangleCorners(const std::vector<Point>& points,
                             double xmin, double ymin, double xmax, double ymax) {
    if (points.size() != 5 ||
        !nearClipCoordinate(points.front().x, points.back().x) ||
        !nearClipCoordinate(points.front().y, points.back().y)) {
        return false;
    }

    bool seen[4] = {false, false, false, false};
    for (size_t i = 0; i < 4; ++i) {
        const Point p = points[i];
        const int xSide = nearClipCoordinate(p.x, xmin) ? 0 :
                          nearClipCoordinate(p.x, xmax) ? 1 : -1;
        const int ySide = nearClipCoordinate(p.y, ymin) ? 0 :
                          nearClipCoordinate(p.y, ymax) ? 1 : -1;
        if (xSide < 0 || ySide < 0) return false;
        const int corner = ySide * 2 + xSide;
        if (seen[corner]) return false;
        seen[corner] = true;
        if (!isAxisAlignedEdge(points[i], points[(i + 1) % 4])) return false;
    }
    return seen[0] && seen[1] && seen[2] && seen[3];
}
} // namespace

bool parseAxisAlignedRectClip(const std::string& data, Rect& rect) {
    const auto figures = parsePathData(data, 0.25);
    if (figures.size() != 1 || !figures.front().closed) return false;

    const auto& points = figures.front().points;
    if (points.size() != 5) return false;

    double xmin = points.front().x, xmax = points.front().x;
    double ymin = points.front().y, ymax = points.front().y;
    for (size_t i = 1; i < 4; ++i) {
        xmin = std::min(xmin, points[i].x);
        xmax = std::max(xmax, points[i].x);
        ymin = std::min(ymin, points[i].y);
        ymax = std::max(ymax, points[i].y);
    }

    if (!std::isfinite(xmin) || !std::isfinite(ymin) ||
        !std::isfinite(xmax) || !std::isfinite(ymax) ||
        xmax - xmin <= kEps || ymax - ymin <= kEps ||
        !hasFourRectangleCorners(points, xmin, ymin, xmax, ymax)) {
        return false;
    }

    rect = Rect{xmin, ymin, xmax, ymax};
    return true;
}

bool transformAxisAlignedRect(const Rect& input, const Matrix& matrix, Rect& output) {
    if (!std::isfinite(input.xmin) || !std::isfinite(input.ymin) ||
        !std::isfinite(input.xmax) || !std::isfinite(input.ymax) ||
        input.xmax <= input.xmin || input.ymax <= input.ymin) {
        return false;
    }

    const Point corners[4] = {
        {input.xmin, input.ymin},
        {input.xmin, input.ymax},
        {input.xmax, input.ymax},
        {input.xmax, input.ymin}
    };
    std::vector<Point> transformed;
    transformed.reserve(4);
    for (const Point& corner : corners) {
        const Point p = matrix.apply(corner);
        if (!std::isfinite(p.x) || !std::isfinite(p.y)) return false;
        transformed.push_back(p);
    }

    for (size_t i = 0; i < transformed.size(); ++i) {
        if (!isAxisAlignedEdge(transformed[i], transformed[(i + 1) % transformed.size()]))
            return false;
    }

    double xmin = transformed.front().x, xmax = transformed.front().x;
    double ymin = transformed.front().y, ymax = transformed.front().y;
    for (const Point& p : transformed) {
        xmin = std::min(xmin, p.x);
        xmax = std::max(xmax, p.x);
        ymin = std::min(ymin, p.y);
        ymax = std::max(ymax, p.y);
    }
    if (xmax - xmin <= kEps || ymax - ymin <= kEps ||
        !hasFourRectangleCorners(
            std::vector<Point>{transformed[0], transformed[1], transformed[2], transformed[3], transformed[0]},
            xmin, ymin, xmax, ymax)) {
        return false;
    }

    output = Rect{xmin, ymin, xmax, ymax};
    return true;
}

bool applyAxisAlignedRectClip(std::vector<Figure>& figures,
                              const std::string& clipPathData,
                              const Matrix& effectiveTransform) {
    Rect localClip{}, pageClip{};
    if (!parseAxisAlignedRectClip(clipPathData, localClip) ||
        !transformAxisAlignedRect(localClip, effectiveTransform, pageClip)) {
        return false;
    }

    figures = clipFigures(figures, pageClip.xmin, pageClip.ymin,
                          pageClip.xmax, pageClip.ymax);
    return true;
}

namespace {
bool isConvexFilledPolygon(const std::vector<Point>& points) {
    if (points.size() < 3) return false;
    double sign = 0.0;
    double totalTurnRadians = 0.0;
    for (size_t i = 0; i < points.size(); ++i) {
        const Point previous = points[(i + points.size() - 1) % points.size()];
        const Point current = points[i];
        const Point next = points[(i + 1) % points.size()];
        const double incomingX = current.x - previous.x;
        const double incomingY = current.y - previous.y;
        const double outgoingX = next.x - current.x;
        const double outgoingY = next.y - current.y;
        const double cross = incomingX * outgoingY - incomingY * outgoingX;
        const double dot = incomingX * outgoingX + incomingY * outgoingY;
        if (std::abs(cross) <= 1e-10) {
            // A straight continuation is fine; a 180-degree reversal is a
            // degenerate/self-touching contour and must use the segment fallback.
            if (dot <= 0.0) return false;
            continue;
        }
        if (sign == 0.0) sign = cross;
        else if ((sign > 0.0) != (cross > 0.0)) return false;
        totalTurnRadians += std::atan2(cross, dot);
    }

    // Consistent turn signs alone do not prove convexity: a pentagram also
    // turns in one direction, but winds twice around its center. A simple
    // convex contour has exactly one signed revolution (+/- 2*pi).
    constexpr double kTwoPi = 6.283185307179586476925286766559;
    return sign != 0.0 &&
        std::abs(std::abs(totalTurnRadians) - kTwoPi) <= 1e-6;
}

bool clipConvexPolygonToRect(const std::vector<Point>& source,
                             double xmin, double ymin, double xmax, double ymax,
                             std::vector<Point>& output) {
    std::vector<Point> polygon = source;
    if (polygon.size() > 1 && distance(polygon.front(), polygon.back()) <= 1e-8)
        polygon.pop_back();
    if (!isConvexFilledPolygon(polygon)) return false;

    enum class Edge { Left, Right, Top, Bottom };
    const auto inside = [=](Point p, Edge e) {
        switch (e) {
        case Edge::Left: return p.x >= xmin;
        case Edge::Right: return p.x <= xmax;
        case Edge::Top: return p.y >= ymin;
        case Edge::Bottom: return p.y <= ymax;
        }
        return false;
    };
    const auto intersect = [=](Point a, Point b, Edge e) {
        if (e == Edge::Left || e == Edge::Right) {
            const double x = e == Edge::Left ? xmin : xmax;
            const double dx = b.x-a.x;
            const double t = std::abs(dx) <= 1e-15 ? 0.0 : (x-a.x)/dx;
            return Point{x, a.y+t*(b.y-a.y)};
        }
        const double y = e == Edge::Top ? ymin : ymax;
        const double dy = b.y-a.y;
        const double t = std::abs(dy) <= 1e-15 ? 0.0 : (y-a.y)/dy;
        return Point{a.x+t*(b.x-a.x), y};
    };
    const Edge edges[] = {Edge::Left, Edge::Right, Edge::Top, Edge::Bottom};
    for (Edge edge : edges) {
        if (polygon.empty()) break;
        std::vector<Point> next;
        next.reserve(polygon.size()+4);
        Point previous = polygon.back();
        bool previousInside = inside(previous, edge);
        for (Point current : polygon) {
            const bool currentInside = inside(current, edge);
            if (currentInside != previousInside) next.push_back(intersect(previous,current,edge));
            if (currentInside) next.push_back(current);
            previous = current;
            previousInside = currentInside;
        }
        polygon.clear();
        for (Point p : next)
            if (polygon.empty() || distance(polygon.back(),p) > 1e-8) polygon.push_back(p);
        if (polygon.size()>1 && distance(polygon.front(),polygon.back())<=1e-8)
            polygon.pop_back();
    }
    if (polygon.size()<3) { output.clear(); return true; }
    double area2=0.0;
    for(size_t k=0;k<polygon.size();++k) {
        const Point a=polygon[k], b=polygon[(k+1)%polygon.size()];
        area2 += a.x*b.y-b.x*a.y;
    }
    if(std::abs(area2)<=1e-10) { output.clear(); return true; }
    polygon.push_back(polygon.front());
    output=std::move(polygon);
    return true;
}

// Intersect a simple filled contour with a rectangle while retaining every
// connected component. Source-edge fragments and the portions of the clip
// boundary inside the contour form directed boundary cycles.
bool clipConcavePolygonToRect(const std::vector<Point>& source,
                              double xmin, double ymin, double xmax, double ymax,
                              std::vector<std::vector<Point>>& output) {
    std::vector<Point> polygon = source;
    if (polygon.size() > 1 && distance(polygon.front(), polygon.back()) <= 1e-8)
        polygon.pop_back();
    if (polygon.size() < 3) return false;

    // The boundary-cycle reconstruction below assumes a simple contour.
    // Self-intersecting figures keep the established segment fallback.
    const auto cross = [](Point a, Point b, Point c) {
        return (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
    };
    for (size_t i=0;i<polygon.size();++i) {
        const Point a=polygon[i], b=polygon[(i+1)%polygon.size()];
        for (size_t j=i+1;j<polygon.size();++j) {
            if (j==i || j==(i+1)%polygon.size() || (j+1)%polygon.size()==i)
                continue;
            const Point c=polygon[j], d=polygon[(j+1)%polygon.size()];
            const double abC=cross(a,b,c), abD=cross(a,b,d);
            const double cdA=cross(c,d,a), cdB=cross(c,d,b);
            if (((abC>1e-10 && abD< -1e-10)||(abC< -1e-10 && abD>1e-10)) &&
                ((cdA>1e-10 && cdB< -1e-10)||(cdA< -1e-10 && cdB>1e-10)))
                return false;
        }
    }

    double area2 = 0.0;
    for (size_t i=0;i<polygon.size();++i) {
        const Point a=polygon[i], b=polygon[(i+1)%polygon.size()];
        area2 += a.x*b.y-b.x*a.y;
    }
    if (std::abs(area2) <= 1e-10) return false;
    const bool ccw = area2 > 0.0;

    const auto pointInside = [&polygon](Point p) {
        bool inside = false;
        for (size_t i=0,j=polygon.size()-1;i<polygon.size();j=i++) {
            const Point a=polygon[i], b=polygon[j];
            if (((a.y>p.y)!=(b.y>p.y)) &&
                p.x < (b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x)
                inside = !inside;
        }
        return inside;
    };

    struct Segment { Point a; Point b; };
    std::vector<Segment> segments;
    segments.reserve(polygon.size()+16);
    for (size_t i=0;i<polygon.size();++i) {
        Point a{}, b{};
        if (clipLine(polygon[i],polygon[(i+1)%polygon.size()],
                     xmin,ymin,xmax,ymax,a,b) && distance(a,b)>1e-8)
            segments.push_back({a,b});
    }

    // Do not return early when no source edge crosses the clip interior.
    // A concave polygon may fully contain the clip rectangle, in which case
    // the four clip-boundary sides themselves form the complete output ring.

    // Rectangle boundary in counter-clockwise order; reverse it for a
    // clockwise source contour so all emitted edges keep the same winding.
    std::vector<Point> corners{{xmin,ymin},{xmax,ymin},{xmax,ymax},{xmin,ymax}};
    if (!ccw) std::reverse(corners.begin(),corners.end());
    for (size_t side=0;side<4;++side) {
        const Point a=corners[side], b=corners[(side+1)%4];
        std::vector<double> ts{0.0,1.0};
        const double dx=b.x-a.x, dy=b.y-a.y;
        for (size_t i=0;i<polygon.size();++i) {
            const Point p=polygon[i], q=polygon[(i+1)%polygon.size()];
            const double ex=q.x-p.x, ey=q.y-p.y;
            const double denom=dx*ey-dy*ex;
            if (std::abs(denom)<=1e-12) continue;
            const double t=((p.x-a.x)*ey-(p.y-a.y)*ex)/denom;
            const double u=((p.x-a.x)*dy-(p.y-a.y)*dx)/denom;
            if (t>1e-9 && t<1.0-1e-9 && u>=-1e-9 && u<=1.0+1e-9)
                ts.push_back(t);
        }
        std::sort(ts.begin(),ts.end());
        ts.erase(std::unique(ts.begin(),ts.end(),[](double x,double y){return std::abs(x-y)<=1e-9;}),ts.end());
        for (size_t i=1;i<ts.size();++i) {
            const double t0=ts[i-1], t1=ts[i], mid=(t0+t1)*0.5;
            const Point m{a.x+mid*dx,a.y+mid*dy};
            if (pointInside(m)) {
                const Point p0{a.x+t0*dx,a.y+t0*dy};
                const Point p1{a.x+t1*dx,a.y+t1*dy};
                if (distance(p0,p1)>1e-8) segments.push_back({p0,p1});
            }
        }
    }

    const auto same = [](Point a,Point b){return distance(a,b)<=1e-6;};
    std::vector<bool> used(segments.size(),false);
    output.clear();
    for (size_t seed=0;seed<segments.size();++seed) {
        if (used[seed]) continue;
        std::vector<Point> ring{segments[seed].a,segments[seed].b};
        used[seed]=true;
        for (size_t guard=0;guard<=segments.size();++guard) {
            if (same(ring.back(),ring.front())) break;
            size_t next=segments.size();
            for (size_t j=0;j<segments.size();++j) {
                if (!used[j] && same(segments[j].a,ring.back())) { next=j; break; }
            }
            if (next==segments.size()) break;
            used[next]=true;
            ring.push_back(segments[next].b);
        }
        if (ring.size()>=4 && same(ring.front(),ring.back())) {
            ring.back()=ring.front();
            double ringArea=0.0;
            for(size_t i=1;i<ring.size();++i)
                ringArea += ring[i-1].x*ring[i].y-ring[i].x*ring[i-1].y;
            if(std::abs(ringArea)>1e-10) output.push_back(std::move(ring));
        }
    }
    return true;
}
} // namespace

std::vector<Figure> clipFigures(const std::vector<Figure>& figures,
                                double xmin, double ymin, double xmax, double ymax) {
    if (!std::isfinite(xmin) || !std::isfinite(ymin) ||
        !std::isfinite(xmax) || !std::isfinite(ymax) ||
        xmin > xmax || ymin > ymax)
        throw std::invalid_argument("Invalid XPS clipping rectangle");

    std::vector<Figure> result;
    for (const auto& figure : figures) {
        if (!figure.visible) continue;

        // XPS Fill implicitly closes a PathFigure even when IsClosed is false.
        // Clipping a convex fill-only polygon as an area creates the new clip
        // boundary edges; segment clipping alone loses those edges and turns
        // a clipped narrow stroke outline into unrelated open line fragments.
        // Non-convex fills and stroked paths retain the conservative legacy path.
        if (figure.filledOnly) {
            std::vector<Point> polygon;
            if (clipConvexPolygonToRect(
                    figure.points, xmin, ymin, xmax, ymax, polygon)) {
                if (polygon.size() >= 4) {
                    Figure clipped = figure;
                    clipped.points = std::move(polygon);
                    clipped.closed = true;
                    result.push_back(std::move(clipped));
                }
                continue;
            }
            std::vector<std::vector<Point>> components;
            if (clipConcavePolygonToRect(
                    figure.points, xmin, ymin, xmax, ymax, components) &&
                !components.empty()) {
                for (auto& component : components) {
                    Figure clipped = figure;
                    clipped.points = std::move(component);
                    clipped.closed = true;
                    result.push_back(std::move(clipped));
                }
                continue;
            }
        }

        Figure run;
        run.filledOnly = figure.filledOnly;
        // A filled XPS PathFigure is implicitly closed even when its source
        // omits the repeated first point. The convex area clipper above handles
        // this for convex contours; include the closing edge in the conservative
        // segment fallback as well so a non-convex fill does not silently lose it.
        const bool needsImplicitFillClose =
            figure.filledOnly && figure.points.size() > 2 &&
            distance(figure.points.front(), figure.points.back()) > 1e-7;
        const size_t segmentCount = figure.points.size() > 1
            ? figure.points.size() - 1 + (needsImplicitFillClose ? 1 : 0) : 0;
        for (size_t i = 0; i < segmentCount; ++i) {
            const Point segmentStart = figure.points[i];
            const Point segmentEnd = i + 1 < figure.points.size()
                ? figure.points[i + 1] : figure.points.front();
            Point c1{}, c2{};
            if (!clipLine(segmentStart, segmentEnd,
                          xmin, ymin, xmax, ymax, c1, c2)) {
                if (run.points.size() > 1) result.push_back(std::move(run));
                run = Figure{};
                run.filledOnly = figure.filledOnly;
                continue;
            }
            if (run.points.empty()) { run.points.push_back(c1); run.points.push_back(c2); }
            else if (distance(run.points.back(), c1) <= 1e-6) {
                if (distance(run.points.back(), c2) > 1e-7) run.points.push_back(c2);
            } else {
                if (run.points.size() > 1) result.push_back(std::move(run));
                run = Figure{};
                run.filledOnly = figure.filledOnly;
                run.points.push_back(c1);
                run.points.push_back(c2);
            }
        }
        if (run.points.size() > 1) result.push_back(std::move(run));
    }
    return result;
}

} // namespace hosaco::xps
