"""Neo4j driver singleton."""
from contextlib import contextmanager
from typing import Iterator

from neo4j import Driver, GraphDatabase, Session

from src.common.settings import get_settings

_driver: Driver | None = None


def get_driver() -> Driver:
    global _driver
    if _driver is None:
        s = get_settings()
        _driver = GraphDatabase.driver(s.neo4j_uri, auth=(s.neo4j_user, s.neo4j_password))
    return _driver


@contextmanager
def session() -> Iterator[Session]:
    with get_driver().session() as sess:
        yield sess


def close() -> None:
    global _driver
    if _driver is not None:
        _driver.close()
        _driver = None
