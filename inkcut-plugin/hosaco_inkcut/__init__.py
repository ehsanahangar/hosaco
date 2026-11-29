"""HOSACO HC-630 device extension for Inkcut."""

def manifest():
    """Return an instantiated Enaml manifest for Inkcut's plugin loader."""
    import enaml
    with enaml.imports():
        from .manifest import HOSACOHC630Manifest
    return HOSACOHC630Manifest()
