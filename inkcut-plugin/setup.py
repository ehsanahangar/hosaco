from setuptools import find_packages, setup

setup(
    name="hosaco-inkcut-plugin",
    version="0.1.0",
    description="Inkcut device profile and verified motion adapter for HOSACO HC-630",
    packages=find_packages(),
    package_data={"hosaco_inkcut": ["manifest.enaml"]},
    include_package_data=True,
    python_requires=">=3.10",
    entry_points={
        "inkcut.plugin": [
            "hosaco_hc630=hosaco_inkcut:manifest",
        ]
    },
)
