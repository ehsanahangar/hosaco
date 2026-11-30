"""HOSACO Inkcut launcher with Persian UI and Windows Qt image workaround."""
import os
import sys


def main():
    # Force the Qt binding used by the packaged Windows build before importing
    # Inkcut/Qt modules. This keeps the translator and UI on the same binding.
    os.environ.setdefault("QT_API", "pyqt5")
    os.environ.setdefault("PYQTGRAPH_QT_LIB", "PyQt5")

    if sys.platform == "win32":
        # Inkcut 2.2.0 + Enaml 0.20 can terminate with a native access violation
        # while converting bundled PNG assets to QImage/QIcon on some Windows
        # systems. These icons are decorative; skip only the optional icon
        # conversion so the normal menus, workspace and device UI can start.
        from inkcut.core import utils as inkcut_utils
        from inkcut.ui.plugin import InkcutPlugin

        def skip_window_icon(self):
            from inkcut.core.utils import log
            log.info(
                "Skipping optional window icon rendering for Windows Qt compatibility"
            )

        inkcut_utils.menu_icon = lambda name: None
        InkcutPlugin.set_window_icon = skip_window_icon

    # Patch only Inkcut's locale hand-off. Inkcut keeps its own application,
    # plugin lifecycle, job model, queue and print workflow.
    from inkcut.core.workbench import InkcutWorkbench
    from .localization import install_persian_translator

    original_set_language = InkcutWorkbench.set_language

    def set_language(workbench, language):
        selected = os.environ.get("HOSACO_LANGUAGE", "fa").strip().lower()
        if selected in ("fa", "fa-ir", "persian", "فارسی"):
            install_persian_translator(workbench)
            return

        from PyQt5.QtCore import Qt
        workbench.application._qapp.setLayoutDirection(Qt.LeftToRight)
        if selected in ("en", "english"):
            original_set_language(workbench, "English")
        else:
            original_set_language(workbench, language)

    InkcutWorkbench.set_language = set_language

    from inkcut.app import main as inkcut_main
    inkcut_main()


if __name__ == "__main__":
    main()
