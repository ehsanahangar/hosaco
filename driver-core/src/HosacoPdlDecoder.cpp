#include "HosacoPdlDecoder.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdlib>
#include <limits>
#include <stdexcept>

namespace hosaco {
namespace {

std::string trim(std::string value) {
    const auto first = std::find_if_not(value.begin(), value.end(),
        [](unsigned char ch) { return std::isspace(ch) != 0; });
    const auto last = std::find_if_not(value.rbegin(), value.rend(),
        [](unsigned char ch) { return std::isspace(ch) != 0; }).base();
    if (first >= last) return {};
    return std::string(first, last);
}

bool parseInteger(const std::string& text, std::int32_t& value) {
    const std::string clean = trim(text);
    if (clean.empty()) return false;
    char* end = nullptr;
    const long long parsed = std::strtoll(clean.c_str(), &end, 10);
    if (!end || *end != '\0' ||
        parsed < std::numeric_limits<std::int32_t>::min() ||
        parsed > std::numeric_limits<std::int32_t>::max()) return false;
    value = static_cast<std::int32_t>(parsed);
    return true;
}

void includePoint(PreviewBounds& bounds, PointMm point) {
    if (!bounds.valid) {
        bounds.minX = bounds.maxX = point.x;
        bounds.minY = bounds.maxY = point.y;
        bounds.valid = true;
        return;
    }
    bounds.minX = std::min(bounds.minX, point.x);
    bounds.minY = std::min(bounds.minY, point.y);
    bounds.maxX = std::max(bounds.maxX, point.x);
    bounds.maxY = std::max(bounds.maxY, point.y);
}

std::vector<std::int32_t> parseCoordinates(const std::string& arguments, bool& valid) {
    std::vector<std::int32_t> values;
    valid = true;
    if (trim(arguments).empty()) return values;
    std::size_t start = 0;
    while (start <= arguments.size()) {
        const std::size_t comma = arguments.find(',', start);
        const std::string token = arguments.substr(start,
            comma == std::string::npos ? std::string::npos : comma - start);
        std::int32_t value = 0;
        if (!parseInteger(token, value)) {
            valid = false;
            return {};
        }
        values.push_back(value);
        if (comma == std::string::npos) break;
        start = comma + 1;
    }
    if ((values.size() % 2) != 0) valid = false;
    return values;
}

} // namespace

PdlPreview decodePdlPreview(const std::string& pdl, double unitsPerMm) {
    if (!std::isfinite(unitsPerMm) || unitsPerMm <= 0.0 || unitsPerMm > 100000.0)
        throw std::invalid_argument("unitsPerMm must be finite and positive");

    PdlPreview result;
    PointMm current{};
    bool relative = false;
    bool penDown = false;
    std::size_t commandIndex = 0;
    std::size_t start = 0;

    while (start <= pdl.size()) {
        const std::size_t separator = pdl.find(';', start);
        std::string command = trim(pdl.substr(start,
            separator == std::string::npos ? std::string::npos : separator - start));
        start = separator == std::string::npos ? pdl.size() + 1 : separator + 1;
        if (command.empty()) continue;
        ++commandIndex;

        if (command == "!PG") {
            result.completed = true;
            continue;
        }
        if (command.size() < 2) {
            result.warnings.push_back("Malformed command at index " + std::to_string(commandIndex));
            continue;
        }
        std::string opcode = command.substr(0, 2);
        std::transform(opcode.begin(), opcode.end(), opcode.begin(),
            [](unsigned char ch) { return static_cast<char>(std::toupper(ch)); });
        const std::string arguments = command.substr(2);

        if (opcode == "IN") {
            current = {};
            relative = false;
            penDown = false;
            continue;
        }
        if (opcode == "PA" || opcode == "PR") {
            relative = opcode == "PR";
            result.relativeCoordinates = result.relativeCoordinates || relative;
            if (trim(arguments).empty()) continue;
        } else if (opcode == "PU") {
            penDown = false;
            if (trim(arguments).empty()) continue;
        } else if (opcode == "PD") {
            penDown = true;
            if (trim(arguments).empty()) continue;
        } else {
            result.warnings.push_back("Unsupported command " + opcode + " at index " +
                                      std::to_string(commandIndex));
            continue;
        }

        bool coordinatesValid = false;
        const auto coordinates = parseCoordinates(arguments, coordinatesValid);
        if (!coordinatesValid) {
            result.warnings.push_back("Invalid coordinate list at index " +
                                      std::to_string(commandIndex));
            continue;
        }
        for (std::size_t i = 0; i < coordinates.size(); i += 2) {
            PointMm target{
                coordinates[i] / unitsPerMm,
                coordinates[i + 1] / unitsPerMm
            };
            if (relative) {
                target.x += current.x;
                target.y += current.y;
            }
            result.segments.push_back({current, target, penDown, commandIndex});
            includePoint(result.bounds, current);
            includePoint(result.bounds, target);
            current = target;
        }
    }

    if (!result.completed) result.warnings.push_back("Job terminator !PG was not found");
    return result;
}

} // namespace hosaco
