"""Unified CLI entrypoint: `kg <command>`."""
import typer

app = typer.Typer(help="Pharmacy KG CLI")


@app.command()
def health() -> None:
    """Ping Neo4j + Postgres."""
    from sqlalchemy import create_engine, text

    from src.common.neo4j_client import session
    from src.common.settings import get_settings

    s = get_settings()
    with session() as sess:
        v = sess.run("CALL dbms.components() YIELD versions RETURN versions[0] AS v").single()
        typer.echo(f"Neo4j OK: {v['v'] if v else 'unknown'}")

    engine = create_engine(s.database_url)
    with engine.connect() as conn:
        v = conn.execute(text("SELECT version()")).scalar()
        typer.echo(f"Postgres OK: {v}")


if __name__ == "__main__":
    app()
