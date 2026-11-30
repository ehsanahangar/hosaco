def test_default_order_uses_translated_registry_label():
    from hosaco_inkcut.launcher import _default_order_from_registry

    class OrderNormal:
        pass

    class OrderReversed:
        pass

    registry = {
        "معکوس": OrderReversed,
        "عادی": OrderNormal,
    }
    assert _default_order_from_registry(registry) == "عادی"


def test_default_order_falls_back_to_a_valid_registered_label():
    from hosaco_inkcut.launcher import _default_order_from_registry

    class OrderMinX:
        pass

    class OrderMaxX:
        pass

    registry = {
        "حداکثر X": OrderMaxX,
        "حداقل X": OrderMinX,
    }
    assert _default_order_from_registry(registry) == "حداقل X"


def test_default_order_rejects_an_empty_registry():
    import pytest
    from hosaco_inkcut.launcher import _default_order_from_registry

    with pytest.raises(RuntimeError, match="ordering registry is empty"):
        _default_order_from_registry({})


def test_dock_item_icon_patch_uses_an_empty_icon_without_converting_enaml_images():
    from hosaco_inkcut.launcher import _disable_dock_item_icon_rendering

    class EmptyIcon:
        pass

    class FakeWidget:
        def setIcon(self, icon):
            self.icon = icon

    class FakeDockItem:
        def set_icon(self, icon):
            raise AssertionError("Original icon conversion should be bypassed")

    class FakeQtDockItemModule:
        QtDockItem = FakeDockItem
        QIcon = EmptyIcon

    class Proxy:
        def __init__(self):
            self.widget = FakeWidget()

    _disable_dock_item_icon_rendering(FakeQtDockItemModule)
    proxy = Proxy()
    FakeQtDockItemModule.QtDockItem.set_icon(proxy, object())

    assert isinstance(proxy.widget.icon, EmptyIcon)


def test_image_view_patch_bypasses_enaml_image_decoding_and_keeps_layout_ratio():
    from hosaco_inkcut.launcher import _disable_image_view_rendering

    class FakeWidget:
        def setPixmap(self, pixmap):
            self.pixmap = pixmap

    class FakeImageView:
        def __init__(self):
            self.widget = FakeWidget()

        def geometry_guard(self):
            class Guard:
                def __enter__(self):
                    return self

                def __exit__(self, exc_type, exc_value, traceback):
                    return False
            return Guard()

        def set_image(self, image):
            raise AssertionError("Original QImage conversion should be bypassed")

        def get_aspect_ratio(self):
            return 0.0

    class FakeQtImageViewModule:
        QtImageView = FakeImageView

    _disable_image_view_rendering(FakeQtImageViewModule)
    view = FakeImageView()
    view.set_image(object())

    assert view.widget.pixmap is None
    assert view.get_aspect_ratio() == 1.0


def test_central_enaml_icon_conversion_returns_empty_qicon():
    from hosaco_inkcut.launcher import _disable_enaml_icon_conversion

    class EmptyIcon:
        pass

    class FakeResourceHelpers:
        QIcon = EmptyIcon

        @staticmethod
        def QIcon_from_Icon(icon):
            raise AssertionError("PNG decoding must be bypassed")

    _disable_enaml_icon_conversion(FakeResourceHelpers)
    result = FakeResourceHelpers.QIcon_from_Icon(object())

    assert isinstance(result, EmptyIcon)


def test_language_defaults_to_english():
    from hosaco_inkcut.launcher import _language_preference

    assert _language_preference({}) == "en"


def test_language_can_be_explicitly_overridden():
    from hosaco_inkcut.launcher import _language_preference

    assert _language_preference({"HOSACO_LANGUAGE": "fa"}) == "fa"
    assert _language_preference({"HOSACO_LANGUAGE": " en "}) == "en"


def test_persian_translator_keeps_untranslated_device_names_visible():
    from hosaco_inkcut.localization import PersianTranslator

    translator = PersianTranslator()
    assert translator.translate("device", "HOSACO HC-630") == "HOSACO HC-630"
    assert translator.translate("device", "Generic Driver") == "Generic Driver"
    assert translator.translate("device", "Device") == "دستگاه"


def test_hosaco_driver_is_first_in_driver_selectors():
    from hosaco_inkcut.launcher import _prioritize_hosaco_drivers

    class Driver:
        def __init__(self, driver_id):
            self.id = driver_id

    drivers = [
        Driver("Inkcut Generic Driver"),
        Driver("Generic Driver"),
        Driver("HOSACO HC-630"),
    ]
    ordered = _prioritize_hosaco_drivers(drivers)
    assert [driver.id for driver in ordered] == [
        "HOSACO HC-630",
        "Generic Driver",
        "Inkcut Generic Driver",
    ]
