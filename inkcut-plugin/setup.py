from setuptools import find_packages, setup

setup(
    name="hosaco-inkcut-plugin",
    version="0.2.8",
    description="HOSACO HC-630 Inkcut driver with Windows print-queue transport, English-first UI and translation fallback",
    packages=find_packages(),
    package_data={"hosaco_inkcut": ["manifest.enaml", "queue_settings.enaml"]},
    include_package_data=True,
    python_requires=">=3.10",
    entry_points={
        "inkcut.plugin": [
            "hosaco_hc630=hosaco_inkcut:create_manifest",
        ]
    },
)
