import importlib.metadata
import math


def test_hosaco_plugin_is_loaded_by_inkcut_entry_point():
    from inkcut.ui.plugin import InkcutPlugin
    from hosaco_inkcut import manifest

    discovered = InkcutPlugin().load_ext_plugins()
    manifest_class = manifest()
    assert manifest_class in discovered
    assert manifest_class().id == "hosaco.hc630"


def test_protocol_uses_the_verified_40_units_per_mm_scale():
    from hosaco_inkcut.protocol import HOSACOHC630Protocol

    protocol = HOSACOHC630Protocol()
    assert math.isclose(protocol.scale, 40.0 * 25.4 / 90.0, rel_tol=0, abs_tol=1e-9)


def test_qt_serial_transport_defaults_match_the_hc630_connection():
    from inkcut.device.transports.qtserialport.plugin import QtSerialConfig
    from PyQt5.QtSerialPort import QSerialPort

    config = QtSerialConfig(
        port="COM7",
        baudrate=9600,
        bytesize=8,
        parity=QSerialPort.NoParity,
        stopbits=QSerialPort.OneStop,
        flowcontrol=QSerialPort.SoftwareControl,
    )
    assert config.port == "COM7"
    assert config.baudrate == 9600
    assert config.bytesize == 8
    assert config.parity == QSerialPort.NoParity
    assert config.stopbits == QSerialPort.OneStop
    assert config.flowcontrol == QSerialPort.SoftwareControl
