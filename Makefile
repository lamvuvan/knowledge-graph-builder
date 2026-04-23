.PHONY: help install up down init-schema ingest normalize load derive embed serve test lint format

help:
	@echo "Pharmacy KG — common commands"
	@echo "  make install        Install Python deps (dev)"
	@echo "  make up             Start Neo4j + Postgres (Docker)"
	@echo "  make up-all         Start all services including qdrant + prefect + app"
	@echo "  make down           Stop all services"
	@echo "  make init-schema    Apply Neo4j constraints + Postgres DDL"
	@echo "  make ingest         Run all crawlers (dav_gov_vn, drugbank_vn, retail)"
	@echo "  make normalize      Run entity resolution + NER pipelines"
	@echo "  make load           Load curated data into Neo4j"
	@echo "  make derive         Compute EQUIVALENT_TO / SUBSTITUTE_FOR edges"
	@echo "  make embed          Compute and index embeddings"
	@echo "  make serve          Start FastAPI + UI"
	@echo "  make review         Start Streamlit HITL review UI"
	@echo "  make test           Run pytest (unit + integration)"
	@echo "  make goldset        Run goldset regression"
	@echo "  make lint           ruff + mypy"

install:
	uv pip install -e '.[dev]' || pip install -e '.[dev]'

up:
	docker compose up -d neo4j postgres

up-all:
	docker compose --profile vector --profile orchestration --profile app up -d

down:
	docker compose --profile vector --profile orchestration --profile app down

init-schema:
	@echo ">> Applying Neo4j constraints"
	docker exec -i kg-neo4j cypher-shell -u neo4j -p $${NEO4J_PASSWORD:-changeme} < schema/neo4j_constraints.cypher
	@echo ">> Postgres schema is applied via initdb on first boot; for re-apply run:"
	@echo "   psql $$DATABASE_URL -f schema/postgres_staging.sql"

ingest:
	python -m src.pipelines.crawlers.dav_gov_vn
	python -m src.pipelines.crawlers.drugbank_vn
	python -m src.pipelines.crawlers.long_chau
	python -m src.pipelines.crawlers.pharmacity
	python -m src.pipelines.crawlers.an_khang

normalize:
	python -m src.pipelines.normalize.ingredient_resolver
	python -m src.pipelines.normalize.atc_classifier
	python -m src.pipelines.normalize.indication_mapper
	python -m src.pipelines.normalize.product_deduper

load:
	python -m src.graph.loader

derive:
	python -m src.graph.derive_edges

embed:
	python -m src.graph.embeddings

serve:
	uvicorn src.api.main:app --host $${API_HOST:-0.0.0.0} --port $${API_PORT:-8000} --reload

review:
	streamlit run src/pipelines/review/app.py

test:
	pytest -v

goldset:
	pytest -v -m goldset

lint:
	ruff check src tests
	mypy src

format:
	ruff format src tests
	ruff check --fix src tests
