import asyncio


class FakeWin32Print:
    PRINTER_ENUM_LOCAL = 2

    def __init__(self):
        self.events = []
        self.payloads = []

    def EnumPrinters(self, flags):
        return [(flags, "HOSACO", "HOSACO HC-630")]

    def OpenPrinter(self, name):
        self.events.append(("OpenPrinter", name))
        return "printer-handle"

    def StartDocPrinter(self, handle, level, doc_info):
        self.events.append(("StartDocPrinter", handle, level, doc_info))
        return 42

    def WritePrinter(self, handle, payload):
        self.events.append(("WritePrinter", handle, bytes(payload)))
        self.payloads.append(bytes(payload))
        return len(payload)

    def EndDocPrinter(self, handle):
        self.events.append(("EndDocPrinter", handle))

    def ClosePrinter(self, handle):
        self.events.append(("ClosePrinter", handle))


def test_queue_transport_uses_xps_pass_and_does_not_open_a_com_port(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.queue_transport import (
        HOSACOQueueConnection,
        HOSACOQueueTransport,
    )

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)

    config = Win32PrinterConfig(printer="HOSACO HC-630")
    transport = HOSACOQueueTransport(config=config)
    connection = HOSACOQueueConnection()
    connection.transport = transport

    async def run():
        await connection.open()
        await connection.write("\r\n;IN;PA0,0;PU1000,1000;!PG;")
        await connection.close()

    asyncio.run(run())

    doc_start = next(e for e in fake.events if e[0] == "StartDocPrinter")
    assert doc_start[3] == (
        "HOSACO HC-630 / Inkcut",
        None,
        "XPS_PASS",
    )
    assert fake.payloads == [b"\r\n;IN;PA0,0;PU1000,1000;!PG;"]
    assert [e[0] for e in fake.events] == [
        "OpenPrinter",
        "StartDocPrinter",
        "WritePrinter",
        "EndDocPrinter",
        "ClosePrinter",
    ]
    assert transport.always_spools is True
    assert transport.connected is False
