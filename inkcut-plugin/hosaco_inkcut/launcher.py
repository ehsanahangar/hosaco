"""HOSACO Inkcut launcher with Persian UI enabled by default."""
import os


def main():
    # Force the Qt binding used by the packaged Windows build before importing
    # Inkcut/Qt modules. This keeps the translator and UI on the same binding.
    os.environ.setdefault("QT_API", "pyqt5")
    os.environ.setdefault("PYQTGRAPH_QT_LIB", "PyQt5")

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
