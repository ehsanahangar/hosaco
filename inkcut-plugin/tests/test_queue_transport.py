import asyncio


class FakeWin32Print:
    PRINTER_ENUM_LOCAL = 2

    def __init__(self):
        self.events = []
        self.payloads = []
        self.short_write_next = False
        self.fail_end_doc = False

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
        if self.short_write_next:
            self.short_write_next = False
            return max(0, len(payload) - 1)
        return len(payload)

    def AbortPrinter(self, handle):
        self.events.append(("AbortPrinter", handle))

    def EndDocPrinter(self, handle):
        self.events.append(("EndDocPrinter", handle))
        if self.fail_end_doc:
            raise OSError("simulated spooler finalization failure")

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
        "WritePrinter",
        "WritePrinter",
        "WritePrinter",
        "WritePrinter",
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

def test_disconnect_without_protocol_terminator_aborts_spooler_job(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)
    transport = HOSACOQueueTransport(
        config=Win32PrinterConfig(printer="HOSACO HC-630"),
        protocol=HOSACOHC630Protocol(),
    )

    async def run():
        await transport.connect()
        await transport.write(b";PD100,100")
        await transport.disconnect()

    asyncio.run(run())

    assert [event[0] for event in fake.events] == [
        "OpenPrinter",
        "StartDocPrinter",
        "WritePrinter",  # protocol initialization
        "WritePrinter",  # incomplete drawing command
        "AbortPrinter",
        "ClosePrinter",
    ]
    assert "EndDocPrinter" not in [event[0] for event in fake.events]
    assert transport.connected is False


def test_partial_spooler_write_aborts_instead_of_submitting_job(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)
    transport = HOSACOQueueTransport(
        config=Win32PrinterConfig(printer="HOSACO HC-630"),
        protocol=HOSACOHC630Protocol(),
    )

    async def run():
        await transport.connect()
        fake.short_write_next = True
        try:
            await transport.write(b";PD100,100")
        except IOError:
            pass
        else:
            raise AssertionError("A short spooler write must fail the transport.")
        await transport.disconnect()

    asyncio.run(run())

    assert [event[0] for event in fake.events][-2:] == [
        "AbortPrinter",
        "ClosePrinter",
    ]
    assert "EndDocPrinter" not in [event[0] for event in fake.events]
    assert transport.connected is False


def test_protocol_initialization_failure_aborts_open_spool_job(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    class FailingInitProtocol(HOSACOHC630Protocol):
        async def init(self):
            raise RuntimeError("simulated protocol initialization failure")

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)
    transport = HOSACOQueueTransport(
        config=Win32PrinterConfig(printer="HOSACO HC-630"),
        protocol=FailingInitProtocol(),
    )

    async def run():
        try:
            await transport.connect()
        except RuntimeError as exc:
            assert "simulated protocol initialization failure" in str(exc)
        else:
            raise AssertionError("A failed protocol initialization must fail connect.")

    asyncio.run(run())

    assert [event[0] for event in fake.events] == [
        "OpenPrinter",
        "StartDocPrinter",
        "AbortPrinter",
        "ClosePrinter",
    ]
    assert "EndDocPrinter" not in [event[0] for event in fake.events]
    assert transport.connection is None
    assert transport.connected is False


def test_invalid_write_after_end_marker_marks_spool_job_failed(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.commands import END_COMMAND
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    fake = FakeWin32Print()
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)
    transport = HOSACOQueueTransport(
        config=Win32PrinterConfig(printer="HOSACO HC-630"),
        protocol=HOSACOHC630Protocol(),
    )

    async def run():
        await transport.connect()
        await transport.write(END_COMMAND)
        try:
            await transport.write("غیر ASCII")
        except UnicodeEncodeError:
            pass
        else:
            raise AssertionError("Non-ASCII plotter data must be rejected.")
        await transport.disconnect()

    asyncio.run(run())

    assert [event[0] for event in fake.events][-2:] == [
        "AbortPrinter",
        "ClosePrinter",
    ]
    assert "EndDocPrinter" not in [event[0] for event in fake.events]
    assert transport.connected is False
    assert transport.connection is None


def test_spooler_finalization_failure_attempts_abort_and_releases_handle(monkeypatch):
    import inkcut.device.transports.printer.plugin as printer_plugin
    from inkcut.device.transports.printer.plugin import Win32PrinterConfig
    from hosaco_inkcut.protocol import HOSACOHC630Protocol
    from hosaco_inkcut.queue_transport import HOSACOQueueTransport

    fake = FakeWin32Print()
    fake.fail_end_doc = True
    monkeypatch.setattr(printer_plugin, "win32print", fake)
    monkeypatch.setattr(printer_plugin, "PRINTER_AVAILABLE", True)
    transport = HOSACOQueueTransport(
        config=Win32PrinterConfig(printer="HOSACO HC-630"),
        protocol=HOSACOHC630Protocol(),
    )

    async def run():
        await transport.connect()
        from hosaco_inkcut.commands import END_COMMAND
        await transport.write(END_COMMAND)
        try:
            await transport.disconnect()
        except OSError as exc:
            assert "simulated spooler finalization failure" in str(exc)
        else:
            raise AssertionError("Spooler finalization error must be reported.")

    asyncio.run(run())

    names = [event[0] for event in fake.events]
    assert names[-3:] == ["AbortPrinter", "ClosePrinter", "ClosePrinter"] or names[-3:] == ["EndDocPrinter", "AbortPrinter", "ClosePrinter"]
    assert names.count("AbortPrinter") == 1
    assert names[-1] == "ClosePrinter"
    assert transport.connection is None
    assert transport.connected is False
