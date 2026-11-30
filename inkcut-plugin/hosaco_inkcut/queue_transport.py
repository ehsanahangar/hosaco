"""Inkcut transport that submits HC-630 PDL to the Windows spooler.

Inkcut's HC-630 protocol already generates the controller's ASCII command
stream. The Windows queue owns the COM port and its serial settings. XPS_PASS
bypasses the XPSDrv rendering filters for this pre-rendered PDL stream while
keeping the job inside the Windows print spooler.
"""
import sys

from inkcut.device.transports.printer.plugin import (
    PrinterTransport,
    Win32PrinterConnection,
)


class HOSACOQueueConnection(Win32PrinterConnection):
    """A Win32 printer connection for pre-rendered HC-630 command data."""

    datatype = "XPS_PASS"

    async def open(self):
        if sys.platform != "win32":
            raise OSError("HOSACO print-queue transport requires Windows.")

        from inkcut.device.transports.printer import plugin as printer_plugin

        win32print = printer_plugin.win32print
        if not printer_plugin.PRINTER_AVAILABLE or win32print is None:
            raise RuntimeError(
                "Windows printer API is unavailable. Install pywin32 and "
                "verify that the Windows Print Spooler service is running."
            )

        printer_name = self.transport.config.printer
        if not printer_name:
            raise RuntimeError("Select an installed Windows printer queue first.")

        handle = win32print.OpenPrinter(printer_name)
        if not handle:
            raise OSError("Windows could not open printer queue: {}".format(printer_name))

        job_id = None
        page_started = False
        try:
            job_id = win32print.StartDocPrinter(
                handle,
                1,
                ("HOSACO HC-630 / Inkcut", None, self.datatype),
            )
            if not job_id:
                raise OSError("Windows did not create a spooler job.")

            # Match Inkcut's native Win32 printer transport lifecycle:
            # StartDocPrinter -> StartPagePrinter -> WritePrinter.
            win32print.StartPagePrinter(handle)
            page_started = True

            # XPS_PASS sends the completed plotter PDL directly to the queue
            # port. No XPS page stream is created by this connection.
            self.printer = handle
            self.job = job_id
            self.transport.connected = True
        except Exception:
            if page_started:
                try:
                    win32print.EndPagePrinter(handle)
                except Exception:
                    pass
            if job_id:
                try:
                    win32print.EndDocPrinter(handle)
                except Exception:
                    pass
            try:
                win32print.ClosePrinter(handle)
            except Exception:
                pass
            raise

    async def write(self, data):
        from inkcut.device.transports.printer import plugin as printer_plugin

        if not self.printer:
            raise IOError("The HOSACO Windows print queue is not open.")

        if isinstance(data, str):
            payload = data.encode("ascii")
        elif isinstance(data, (bytes, bytearray, memoryview)):
            payload = bytes(data)
        else:
            raise TypeError("HC-630 print data must be ASCII text or bytes.")

        try:
            payload.decode("ascii")
        except UnicodeDecodeError as exc:
            raise ValueError("HC-630 controller commands must be ASCII.") from exc

        written = printer_plugin.win32print.WritePrinter(self.printer, payload)
        if written is not None and int(written) != len(payload):
            raise IOError(
                "Windows spooler accepted {} of {} bytes.".format(
                    int(written), len(payload)
                )
            )

    async def close(self):
        from inkcut.device.transports.printer import plugin as printer_plugin

        win32print = printer_plugin.win32print
        handle = self.printer
        try:
            if handle:
                win32print.EndPagePrinter(handle)
        finally:
            try:
                if handle:
                    win32print.EndDocPrinter(handle)
            finally:
                try:
                    if handle:
                        win32print.ClosePrinter(handle)
                finally:
                    self.printer = None
                    self.job = None
                    self.transport.connected = False


class HOSACOQueueTransport(PrinterTransport):
    """Inkcut's native printer transport with HC-630 XPS_PASS connection."""

    def _default_connection(self):
        return HOSACOQueueConnection()
