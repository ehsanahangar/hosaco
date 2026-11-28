#include "HosacoProtocol.hpp"
#include <iostream>
#include <stdexcept>

int main() {
    const std::string expected = "\r\n;IN;PA0,0;PU1000,1000;PD2600,1000,2600,2600,1000,2600,1000,1000;PU0,0;!PG;";
    const auto actual = hosaco::makeSquareTest();
    if (actual != expected) {
        std::cerr << "Protocol regression test FAILED\nExpected: " << expected << "\nActual:   " << actual << "\n";
        return 1;
    }
    std::cout << "PASS: generated command exactly matches the square command verified on HC-630.\n";
    std::cout << actual << "\n";
    return 0;
}
