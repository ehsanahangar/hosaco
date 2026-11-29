"""Inkcut protocol adapter for HOSACO HC-630."""
from atom.api import Float
from inkcut.core.svg import INKCUT_DPI
from inkcut.device.plugin import DeviceProtocol

from .commands import END_COMMAND, START_COMMAND, move_command


class HOSACOHC630Protocol(DeviceProtocol):
    """Minimal absolute-motion protocol for the tested HC-630 command set."""

    # 40 controller units/mm expressed in Inkcut's internal 90-DPI units.
    scale = Float(40.0 * 25.4 / INKCUT_DPI)

    async def init(self):
        await self.write(START_COMMAND)

    async def move(self, x, y, z, absolute=True):
        if not absolute:
            raise NotImplementedError(
                "HC-630 v1 uses absolute coordinates only"
            )
        await self.write(move_command(x, y, bool(z)))

    async def finish(self):
        await self.write(END_COMMAND)
