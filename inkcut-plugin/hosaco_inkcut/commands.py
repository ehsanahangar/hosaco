"""Pure command-generation helpers for the verified HC-630 motion dialect.

The device scale and serial settings are based on a user-confirmed 40 x 40 mm
pen test on COM7. This is not a claim that every HP-GL command is supported.
"""
from __future__ import annotations

import math

INKCUT_DPI = 90.0
DEVICE_UNITS_PER_MM = 40.0
UNITS_PER_DIP = DEVICE_UNITS_PER_MM * 25.4 / INKCUT_DPI

START_COMMAND = "\r\n;IN;PA0,0"
END_COMMAND = ";PU0,0;!PG;"


def dip_to_controller_units(value: float) -> int:
    """Convert one Inkcut 90-DPI coordinate to the HC-630's 40 units/mm."""
    number = float(value)
    if not math.isfinite(number):
        raise ValueError("coordinate must be finite")
    result = round(number * UNITS_PER_DIP)
    if result < -(2**31) or result > (2**31 - 1):
        raise OverflowError("coordinate is outside the controller integer range")
    return int(result)


def move_command(x_dip: float, y_dip: float, pen_down: bool) -> str:
    """Format one absolute PU or PD movement using the validated dialect."""
    x = dip_to_controller_units(x_dip)
    y = dip_to_controller_units(y_dip)
    opcode = "PD" if pen_down else "PU"
    return f";{opcode}{x},{y}"
