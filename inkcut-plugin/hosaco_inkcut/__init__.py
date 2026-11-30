"""HOSACO HC-630 Inkcut extension package.

The entry-point factory deliberately has a name different from the
manifest submodule to avoid Python replacing the package attribute
with the imported module during Inkcut plugin discovery.
"""


def create_manifest():
    """Return an instantiated Enaml manifest for Inkcut's plugin loader."""
    import enaml

    with enaml.imports():
        from .manifest import HOSACOHC630Manifest

    return HOSACOHC630Manifest()
