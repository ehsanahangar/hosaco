"""HOSACO Inkcut launcher with English-first UI and Windows Qt workarounds."""
import os
import sys


def _language_preference(environ=None):
    """Use English by default; keep Persian opt-in until driver validation."""
    environ = os.environ if environ is None else environ
    return environ.get("HOSACO_LANGUAGE", "en").strip().lower()


def _default_order_from_registry(registry):
    """Return a valid order enum value, respecting translated registry labels."""
    for label, handler in registry.items():
        if getattr(handler, "__name__", "") == "OrderNormal":
            return label

    labels = sorted(registry)
    if labels:
        return labels[0]
    raise RuntimeError("Inkcut ordering registry is empty")



def _prioritize_hosaco_drivers(drivers):
    """Put the HC-630 first in Inkcut driver selectors and fresh defaults."""
    return sorted(
        drivers,
        key=lambda driver: (
            getattr(driver, "id", "") != "HOSACO HC-630",
            getattr(driver, "id", "").casefold(),
        ),
    )


def _patch_hosaco_driver_priority():
    """Keep HOSACO first whenever Inkcut rebuilds its driver registry."""
    from inkcut.device.plugin import DevicePlugin

    original = getattr(
        DevicePlugin,
        "_hosaco_original_refresh_drivers",
        DevicePlugin._refresh_drivers,
    )

    def refresh_drivers(plugin):
        original(plugin)
        plugin.drivers = _prioritize_hosaco_drivers(plugin.drivers)

    DevicePlugin._hosaco_original_refresh_drivers = original
    DevicePlugin._refresh_drivers = refresh_drivers

def _disable_dock_item_icon_rendering(qt_dock_item_module):
    """Avoid Enaml PNG-to-QIcon conversion for optional dock item icons.

    Enaml 0.20's QtDockItem.set_icon converts bundled Enaml images through
    QImage_from_Image. On affected Windows Qt builds this causes a native
    access violation while the workspace is being assembled. The dock icon
    is decorative, so keep the dock item and its title but install an empty
    QIcon instead.
    """
    def skip_dock_item_icon(self, icon):
        self.widget.setIcon(qt_dock_item_module.QIcon())

    qt_dock_item_module.QtDockItem.set_icon = skip_dock_item_icon


def _disable_image_view_rendering(qt_image_view_module):
    """Skip optional Enaml ImageView PNG decoding on affected Windows builds.

    Inkcut uses ImageView for small decorative setting illustrations
    (dimensions, padding, rotation, ordering). On some Windows Qt builds,
    Enaml 0.20 crashes in QImage_from_Image while decoding these bundled
    resources. The actual vector preview is a separate PlotView and is not
    affected. Keep each ImageView's layout slot with a null pixmap and a
    stable aspect ratio; all accompanying controls remain functional.
    """
    def skip_image_view_image(self, image):
        with self.geometry_guard():
            self.widget.setPixmap(None)

    def stable_image_view_aspect_ratio(self):
        return 1.0

    qt_image_view_module.QtImageView.set_image = skip_image_view_image
    qt_image_view_module.QtImageView.get_aspect_ratio = (
        stable_image_view_aspect_ratio
    )



def _disable_enaml_icon_conversion(q_resource_helpers_module):
    """Return empty QIcons before Enaml decodes optional bundled PNG assets.

    Some Windows Qt builds crash natively in QImage_from_Image when ordinary
    Enaml buttons/actions convert their decorative icons. This is the common
    conversion path used by QtAbstractButton and other Qt widgets. Replacing
    QIcon_from_Icon centrally leaves labels, actions, controls and vector
    PlotView rendering intact while omitting only optional Enaml icons.
    """
    def empty_qicon(icon):
        return q_resource_helpers_module.QIcon()

    q_resource_helpers_module.QIcon_from_Icon = empty_qicon


def _patch_localized_job_order_default():
    """Keep Inkcut's default Job.order inside its translated Enum choices.

    Inkcut builds ordering.REGISTRY from QApplication.translate() results,
    but its stock Job._default_order() hardcodes the English label "Normal".
    When the Persian translator is active before job models are imported,
    that hardcoded value is not a valid Atom Enum member. Resolve the default
    from the actual registry key for OrderNormal instead.
    """
    from inkcut.job import ordering
    from inkcut.job.models import Job

    def default_order(self):
        return _default_order_from_registry(ordering.REGISTRY)

    Job._default_order = default_order


def _make_console_logging_safe():
    """Prevent localized log messages from raising console encoding errors."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(errors="backslashreplace")
            except (OSError, ValueError):
                pass


def main():
    # Keep console diagnostics from failing on legacy Windows code pages.
    _make_console_logging_safe()

    # Force the Qt binding used by the packaged Windows build before importing
    # Inkcut/Qt modules. This keeps the translator and UI on the same binding.
    os.environ.setdefault("QT_API", "pyqt5")
    os.environ.setdefault("PYQTGRAPH_QT_LIB", "PyQt5")

    if sys.platform == "win32":
        # Inkcut 2.2.0 + Enaml 0.20 can terminate with a native access violation
        # while converting bundled PNG assets to QImage/QIcon on some Windows
        # systems. These images are decorative; skip only their optional
        # conversion so the normal menus, workspace, controls and preview work.
        from inkcut.core import utils as inkcut_utils
        from inkcut.ui.plugin import InkcutPlugin
        from enaml.qt import qt_dock_item, qt_image_view, q_resource_helpers

        def skip_window_icon(self):
            from inkcut.core.utils import log
            log.info(
                "Skipping optional window icon rendering for Windows Qt compatibility"
            )

        inkcut_utils.menu_icon = lambda name: None
        InkcutPlugin.set_window_icon = skip_window_icon
        _disable_enaml_icon_conversion(q_resource_helpers)
        _disable_dock_item_icon_rendering(qt_dock_item)
        _disable_image_view_rendering(qt_image_view)

        from inkcut.core.utils import log
        log.info(
            "Skipping optional Enaml QIcon conversion for Windows Qt compatibility"
        )
        log.info(
            "Skipping optional dock item icon rendering for Windows Qt compatibility"
        )
        log.info(
            "Skipping optional ImageView image decoding for Windows Qt compatibility"
        )

    # Patch only Inkcut's locale hand-off. Inkcut keeps its own application,
    # plugin lifecycle, job model, queue and print workflow.
    from inkcut.core.workbench import InkcutWorkbench
    from .localization import install_persian_translator

    original_set_language = InkcutWorkbench.set_language

    def set_language(workbench, language):
        selected = _language_preference()
        if selected in ("fa", "fa-ir", "persian", "فارسی"):
            install_persian_translator(workbench)
        else:
            from PyQt5.QtCore import Qt
            workbench.application._qapp.setLayoutDirection(Qt.LeftToRight)
            if selected in ("en", "english"):
                original_set_language(workbench, "English")
            else:
                original_set_language(workbench, language)

        # Load the Job ordering registry after the selected translator is
        # installed, then put the HOSACO driver first in every driver list.
        _patch_localized_job_order_default()
        _patch_hosaco_driver_priority()

    InkcutWorkbench.set_language = set_language

    from inkcut.app import main as inkcut_main
    inkcut_main()


if __name__ == "__main__":
    main()
