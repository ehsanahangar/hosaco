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
