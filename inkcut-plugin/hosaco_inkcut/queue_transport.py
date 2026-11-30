"""Inkcut transport that submits HC-630 PDL to the Windows spooler.

Inkcut's HC-630 protocol already generates the controller's ASCII command
stream. The Windows queue owns the COM port and its serial settings. XPS_PASS
bypasses the XPSDrv rendering filters for this pre-rendered PDL stream while
keeping the job inside the Windows print spooler.
"""
import sys

from atom.api import Bool
from inkcut.device.transports.printer.plugin import (
    PrinterTransport,
    Win32PrinterConnection,
)


class HOSACOQueueConnection(Win32PrinterConnection):
    """A Win32 printer connection for pre-rendered HC-630 command data."""

    datatype = "XPS_PASS"
    _job_complete = Bool(False)
    _job_failed = Bool(False)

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
        try:
            job_id = win32print.StartDocPrinter(
                handle,
                1,
                ("HOSACO HC-630 / Inkcut", None, self.datatype),
            )
            if not job_id:
                raise OSError("Windows did not create a spooler job.")

            # A spool job is committed only after the protocol terminator
            # has been written successfully. Until then, disconnect/error
            # must abort the spool file rather than submit partial motion data.
            self.printer = handle
            self.job = job_id
            self._job_complete = False
            self._job_failed = False
            self.transport.connected = True
        except Exception:
            if job_id:
                try:
                    win32print.AbortPrinter(handle)
                except Exception:
                    pass
            try:
                win32print.ClosePrinter(handle)
            except Exception:
                pass
            self.printer = None
            self.job = None
            self._job_complete = False
            self._job_failed = False
            self.transport.connected = False
            raise

    async def write(self, data):
        from inkcut.device.transports.printer import plugin as printer_plugin

        if not self.printer:
            raise IOError("The HOSACO Windows print queue is not open.")

        try:
            if isinstance(data, str):
                payload = data.encode("ascii")
            elif isinstance(data, (bytes, bytearray, memoryview)):
                payload = bytes(data)
            else:
                raise TypeError("HC-630 print data must be ASCII text or bytes.")

            payload.decode("ascii")
            written = printer_plugin.win32print.WritePrinter(self.printer, payload)
            if written is None or int(written) != len(payload):
                actual = "unknown" if written is None else str(int(written))
                raise IOError(
                    "Windows spooler accepted {} of {} bytes.".format(
                        actual, len(payload)
                    )
                )

            # Every subsequent write invalidates a previous terminator.
            # Only a successfully written final terminator completes the job.
            from .commands import END_COMMAND
            self._job_complete = payload.endswith(END_COMMAND.encode("ascii"))
        except Exception:
            self._job_failed = True
            raise

    async def close(self):
        from inkcut.device.transports.printer import plugin as printer_plugin

        win32print = printer_plugin.win32print
        handle = self.printer
        try:
            if handle and self.job:
                if self._job_complete and not self._job_failed:
                    try:
                        win32print.EndDocPrinter(handle)
                    except Exception:
                        # If spooler finalization fails, do not let an
                        # incomplete job reach the cutter.
                        try:
                            win32print.AbortPrinter(handle)
                        except Exception:
                            pass
                        raise
                else:
                    # Closing with no END_COMMAND (including user cancel or
                    # transport/write error) must discard the partial job.
                    win32print.AbortPrinter(handle)
        finally:
            try:
                if handle:
                    win32print.ClosePrinter(handle)
            finally:
                self.printer = None
                self.job = None
                self._job_complete = False
                self._job_failed = False
                self.transport.connected = False


class HOSACOQueueTransport(PrinterTransport):
    """Inkcut's native printer transport with HC-630 XPS_PASS connection."""

    def _default_connection(self):
        return HOSACOQueueConnection()

    async def connect(self):
        try:
            await super().connect()
        except Exception:
            # PrinterTransport.connect() does not close a connection when
            # protocol.init() fails. Ensure that the open spool file is
            # aborted and the Win32 handle is released in that case.
            if self.connection:
                try:
                    await self.connection.close()
                except Exception:
                    pass
                self.connection = None
            raise

    async def disconnect(self):
        connection = self.connection
        try:
            await super().disconnect()
        finally:
            # close() releases the native handle in its own finally block.
            # Do not keep a stale Atom connection if spooler finalization
            # or abort reports an error after the handle was released.
            if connection is not None and not connection.printer:
                self.connection = None
