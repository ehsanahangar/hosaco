import math
import pytest

from hosaco_inkcut.commands import (
    DEVICE_UNITS_PER_MM,
    END_COMMAND,
    START_COMMAND,
    dip_to_controller_units,
    move_command,
)


def mm_to_dip(mm):
    return mm * 90.0 / 25.4


def test_confirmed_40mm_square_coordinates():
    assert DEVICE_UNITS_PER_MM == 40.0
    assert dip_to_controller_units(mm_to_dip(25.0)) == 1000
    assert dip_to_controller_units(mm_to_dip(65.0)) == 2600


def test_move_commands_match_confirmed_controller_units():
    assert move_command(mm_to_dip(25), mm_to_dip(25), False) == ";PU1000,1000"
    assert move_command(mm_to_dip(65), mm_to_dip(25), True) == ";PD2600,1000"
    assert move_command(mm_to_dip(65), mm_to_dip(65), True) == ";PD2600,2600"
    assert move_command(mm_to_dip(25), mm_to_dip(65), True) == ";PD1000,2600"


def test_start_and_finish_are_the_recorded_device_sequence():
    assert START_COMMAND == "\r\n;IN;PA0,0"
    assert END_COMMAND == ";PU0,0;!PG;"


@pytest.mark.parametrize("value", [math.nan, math.inf, -math.inf])
def test_non_finite_coordinates_are_rejected(value):
    with pytest.raises(ValueError):
        dip_to_controller_units(value)


def test_integer_overflow_is_rejected():
    with pytest.raises(OverflowError):
        dip_to_controller_units(1e20)
