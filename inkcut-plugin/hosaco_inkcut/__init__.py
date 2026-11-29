"""HOSACO HC-630 device extension for Inkcut."""

def manifest():
    """Return the Enaml manifest class used by Inkcut's plugin loader."""
    import enaml
    with enaml.imports():
        from .manifest import HOSACOHC630Manifest
    return HOSACOHC630Manifest
