#include "XpsGeometry.hpp"
#include "XpsJobConverter.hpp"
#include <cmath>
#include <iostream>
#include <stdexcept>
#include <string>

using hosaco::xps::Figure;
using hosaco::xps::Matrix;
using hosaco::xps::Point;

namespace {
bool near(double a, double b, double e = 1e-6) { return std::abs(a - b) <= e; }
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
}

int main() {
    try {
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

        // Elliptical arc path command.
        auto arc = hosaco::xps::parsePathData("M0,0 A10,10 0 0,1 20,0", 0.25);
        require(arc.size() == 1 && arc[0].points.size() > 3, "arc flattening");
        require(near(arc[0].points.back().x, 20) && near(arc[0].points.back().y, 0), "arc endpoint");

        // XPS six-value affine matrix parsing and application.
        Matrix translate = Matrix::parse("1,0,0,1,5,10");
        Point moved = translate.apply({2, 3});
        require(near(moved.x, 7) && near(moved.y, 13), "affine translation");

        // Liang-Barsky clipping keeps every generated vertex in the requested region.
        auto clipped = hosaco::xps::clipFigures(
            hosaco::xps::parsePathData("M-5,5 L15,5 L15,15"), 0, 0, 10, 10);
        require(!clipped.empty(), "clipping produced no figures");
        for (const auto& fig : clipped) for (const auto& pt : fig.points) {
            require(pt.x >= -1e-6 && pt.x <= 10 + 1e-6 && pt.y >= -1e-6 && pt.y <= 10 + 1e-6,
                    "clipped point outside rectangle");
        }


        // FixedPage DIP -> HC-630 command conversion. 40mm at 96 DPI equals 151.1811 DIPs.
        const double dip40 = 40.0 * 96.0 / 25.4;
        auto pageSquare = hosaco::xps::parsePathData(
            "M0,0 L151.1811023622,0 151.1811023622,151.1811023622 0,151.1811023622 Z");
        const std::string pagePdl = hosaco::xps::buildPageJob(pageSquare, dip40, dip40);
        const std::string expectedPagePdl =
            "\r\n;IN;PA0,0;PU400,400;PD2000,400,2000,2000,400,2000,400,400;PU0,0;!PG;";
        require(pagePdl == expectedPagePdl, "FixedPage DIP-to-plotter conversion");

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

        std::cout << "PASS: XPS path parsing, curves, arcs, affine transform, and clipping.\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "FAIL: " << e.what() << "\n";
        return 1;
    }
}
