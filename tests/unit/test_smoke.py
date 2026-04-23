def test_package_imports() -> None:
    import src  # noqa: F401
    from src import __version__

    assert __version__
