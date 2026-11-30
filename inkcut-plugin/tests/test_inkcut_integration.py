import asyncio
import math


def test_hosaco_plugin_is_loaded_by_inkcut_entry_point():
    from inkcut.ui.plugin import InkcutPlugin
    from hosaco_inkcut import create_manifest

    discovered = InkcutPlugin().load_ext_plugins()
    assert create_manifest in discovered
    manifest_instance = create_manifest()
    assert manifest_instance.id == "hosaco.hc630"


def test_manifest_registers_hc630_protocol_and_windows_queue_transport():
    from inkcut.device.extensions import (
        DEVICE_TRANSPORT_POINT,
        DeviceDriver,
        DeviceProtocol,
        DeviceTransport,
    )
    from hosaco_inkcut import create_manifest

    manifest_instance = create_manifest()
    extensions = manifest_instance.extensions

    driver_ext = next(e for e in extensions if e.id == "hosaco_hc630_driver")
    protocol_ext = next(e for e in extensions if e.id == "hosaco_hc630_protocol")
    transport_ext = next(e for e in extensions if e.id == "hosaco_hc630_transport")
    assert protocol_ext.point == "inkcut.device.protocols"
    assert transport_ext.point == DEVICE_TRANSPORT_POINT

    drivers = [child for child in driver_ext.children if isinstance(child, DeviceDriver)]
    protocols = [child for child in protocol_ext.children if isinstance(child, DeviceProtocol)]
    transports = [child for child in transport_ext.children if isinstance(child, DeviceTransport)]
    assert len(drivers) == len(protocols) == len(transports) == 1

    driver = drivers[0]
    protocol = protocols[0]
    transport = transports[0]
    assert driver.id == "HOSACO HC-630"
    assert driver.name == "HOSACO HC-630"
    assert driver.manufacturer == "HOSACO"
    assert driver.model == "HC-630"
    assert driver.protocols == ["hosaco-hc630"]
    assert driver.connections == ["hosaco_queue"]
    assert driver.get_connection_config("hosaco_queue") == {
        "printer": "HOSACO HC-630"
    }
    assert protocol.id == "hosaco-hc630"
    assert transport.id == "hosaco_queue"
    assert transport.name == "HOSACO Windows Print Queue"


def test_protocol_uses_the_verified_40_units_per_mm_scale():
    from hosaco_inkcut.protocol import HOSACOHC630Protocol

    protocol = HOSACOHC630Protocol()
    assert math.isclose(protocol.scale, 40.0 * 25.4 / 90.0, rel_tol=0, abs_tol=1e-9)


def test_protocol_stream_matches_the_confirmed_square_command_sequence():
    from inkcut.device.plugin import DebugTransport
    from hosaco_inkcut.protocol import HOSACOHC630Protocol

    protocol = HOSACOHC630Protocol()
    transport = DebugTransport(protocol=protocol)

    async def run():
        await transport.connect()
        dip = lambda mm: mm * 90.0 / 25.4
        await protocol.move(dip(25), dip(25), 0)
        await protocol.move(dip(65), dip(25), 1)
        await protocol.move(dip(65), dip(65), 1)
        await protocol.move(dip(25), dip(65), 1)
        await protocol.move(dip(25), dip(25), 1)
        await protocol.finish()
        await transport.disconnect()

    asyncio.run(run())
    expected = (
        "\r\n;IN;PA0,0"
        ";PU1000,1000"
        ";PD2600,1000"
        ";PD2600,2600"
        ";PD1000,2600"
        ";PD1000,1000"
        ";PU0,0;!PG;"
    )
    assert transport.buffer.getvalue().decode("ascii") == expected


def test_installed_plugin_version_matches_bundle_version():
    from importlib.metadata import version

    assert version("hosaco-inkcut-plugin") == "0.2.8"
