import asyncio
import importlib.metadata
import math


def test_hosaco_plugin_is_loaded_by_inkcut_entry_point():
    from inkcut.ui.plugin import InkcutPlugin
    from hosaco_inkcut import manifest

    discovered = InkcutPlugin().load_ext_plugins()
    assert manifest in discovered
    manifest_instance = manifest()
    assert manifest_instance.id == "hosaco.hc630"


def test_manifest_exposes_a_named_hosaco_driver_and_native_protocol():
    from enaml.workbench.api import Extension
    from inkcut.device.extensions import DeviceDriver, DeviceProtocol
    from hosaco_inkcut import manifest

    manifest_instance = manifest()
    extensions = manifest_instance.get_children(Extension)

    driver_extensions = [e for e in extensions if e.id == "hosaco_hc630_driver"]
    protocol_extensions = [e for e in extensions if e.id == "hosaco_hc630_protocol"]
    assert len(driver_extensions) == 1
    assert len(protocol_extensions) == 1

    drivers = driver_extensions[0].get_children(DeviceDriver)
    protocols = protocol_extensions[0].get_children(DeviceProtocol)
    assert len(drivers) == 1
    assert len(protocols) == 1

    driver = drivers[0]
    protocol = protocols[0]
    assert driver.id == "HOSACO HC-630"
    assert driver.manufacturer == "HOSACO"
    assert driver.model == "HC-630"
    assert driver.protocols == ["hosaco-hc630"]
    assert driver.connections == ["qtserial"]
    assert driver.get_connection_config("qtserial") == {
        "port": "COM8",
        "baudrate": 9600,
        "bytesize": 8,
        "parity": 0,
        "stopbits": 1,
        "flowcontrol": 2,
    }
    assert protocol.id == "hosaco-hc630"


def test_protocol_uses_the_verified_40_units_per_mm_scale():
    from hosaco_inkcut.protocol import HOSACOHC630Protocol

    protocol = HOSACOHC630Protocol()
    assert math.isclose(protocol.scale, 40.0 * 25.4 / 90.0, rel_tol=0, abs_tol=1e-9)


def test_qt_serial_transport_defaults_match_the_hc630_connection():
    from inkcut.device.transports.qtserialport.plugin import QtSerialConfig
    from PyQt5.QtSerialPort import QSerialPort

    config = QtSerialConfig(
        port="COM8",
        baudrate=9600,
        bytesize=8,
        parity=QSerialPort.NoParity,
        stopbits=QSerialPort.OneStop,
        flowcontrol=QSerialPort.SoftwareControl,
    )
    assert config.port == "COM8"
    assert config.baudrate == 9600
    assert config.bytesize == 8
    assert config.parity == QSerialPort.NoParity
    assert config.stopbits == QSerialPort.OneStop
    assert config.flowcontrol == QSerialPort.SoftwareControl


def test_protocol_stream_matches_confirmed_physical_square_sequence():
    from inkcut.device.plugin import DebugTransport
    from hosaco_inkcut.protocol import HOSACOHC630Protocol

    protocol = HOSACOHC630Protocol()
    transport = DebugTransport(protocol=protocol)

    async def run():
        await transport.connect()
        # Inkcut uses 90-DPI internal units. The physical test was from
        # (25,25) mm to (65,65) mm and used 40 controller units/mm.
        dip = lambda mm: mm * 90.0 / 25.4
        await protocol.move(dip(25), dip(25), 0)
        await protocol.move(dip(65), dip(25), 1)
        await protocol.move(dip(65), dip(65), 1)
        await protocol.move(dip(25), dip(65), 1)
        await protocol.move(dip(25), dip(25), 1)
        # Inkcut lifts the pen after the path; finish then returns to origin.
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
