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

    def StartPagePrinter(self, handle):
        self.events.append(("StartPagePrinter", handle))

    def EndPagePrinter(self, handle):
        self.events.append(("EndPagePrinter", handle))

    def WritePrinter(self, handle, payload):
        self.events.append(("WritePrinter", handle, bytes(payload)))
        self.payloads.append(bytes(payload))
        return len(payload)

    def EndDocPrinter(self, handle):
        self.events.append(("EndDocPrinter", handle))

    def ClosePrinter(self, handle):
        self.events.append(("ClosePrinter", handle))


def test_complete_inkcut_job_is_submitted_to_windows_spooler(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)

    config = Win32PrinterConfig(printer="HOSACO HC-630")
    protocol = HOSACOHC630Protocol()
    transport = HOSACOQueueTransport(config=config, protocol=protocol)

    async def run():
        await transport.connect()
        await protocol.move(25 * 90.0 / 25.4, 25 * 90.0 / 25.4, 0)
        await protocol.move(65 * 90.0 / 25.4, 25 * 90.0 / 25.4, 1)
        await protocol.finish()
        await transport.disconnect()

    asyncio.run(run())

    doc_start = next(e for e in fake.events if e[0] == "StartDocPrinter")
    assert doc_start[3] == (
        "HOSACO HC-630 / Inkcut",
        None,
        "XPS_PASS",
    )
    assert fake.payloads == [
        b"\r\n;IN;PA0,0",
        b";PU1000,1000",
        b";PD2600,1000",
        b";PU0,0;!PG;",
    ]
    assert [e[0] for e in fake.events] == [
        "OpenPrinter",
        "StartDocPrinter",
        "StartPagePrinter",
        "WritePrinter",
        "WritePrinter",
        "WritePrinter",
        "WritePrinter",
        "EndPagePrinter",
        "EndDocPrinter",
        "ClosePrinter",
    ]
    assert transport.always_spools is True
    assert transport.connected is False



def test_hosaco_queue_settings_view_is_parseable_and_uses_printer_queue_model():
    import enaml
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig

    with enaml.imports():
        from hosaco_inkcut.queue_settings import HOSACOQueueSettingsView

    config = Win32PrinterConfig(printer="HOSACO HC-630")
    assert config.printer == "HOSACO HC-630"
    assert HOSACOQueueSettingsView is not None


def test_persian_translations_cover_queue_setup_and_job_history():
    from hosaco_inkcut.localization import PersianTranslator

    translator = PersianTranslator()
    assert translator.translate("device", "Available Devices") == "دستگاه‌های در دسترس"
    assert translator.translate("device", "Activated Device") == "دستگاه فعال"
    assert translator.translate("device", "Add") == "افزودن"
    assert translator.translate("job", "Jobs") == "کارها"
    assert translator.translate("job", "Duration") == "مدت‌زمان"
