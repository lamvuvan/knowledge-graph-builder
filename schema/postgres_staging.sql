-- Postgres staging schema for raw + normalized drug data before loading into Neo4j.
-- Apply with: psql $DATABASE_URL -f schema/postgres_staging.sql

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS curated;
CREATE SCHEMA IF NOT EXISTS ops;

-- =============================================================================
-- STAGING: one table per external source. Raw-ish, minimally validated.
-- =============================================================================

CREATE TABLE IF NOT EXISTS staging.merchant_sku (
    sku                  TEXT PRIMARY KEY,
    name                 TEXT NOT NULL,
    price_vnd            BIGINT,
    stock_qty            INTEGER,
    barcode              TEXT,
    registration_number  TEXT,
    package_size         TEXT,
    description          TEXT,
    raw                  JSONB,
    ingested_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS staging.dav_gov_vn_drug (
    registration_number  TEXT PRIMARY KEY,
    name                 TEXT NOT NULL,
    active_ingredients   TEXT,
    strength             TEXT,
    dosage_form          TEXT,
    manufacturer         TEXT,
    country              TEXT,
    atc_code             TEXT,
    is_prescription      BOOLEAN,
    status               TEXT,
    valid_from           DATE,
    valid_to             DATE,
    source_url           TEXT,
    raw_html_path        TEXT,
    crawled_at           TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS staging.drugbank_vn_drug (
    id                   TEXT PRIMARY KEY,  -- drugbank.vn internal id / slug
    name                 TEXT NOT NULL,
    registration_number  TEXT,
    active_ingredients   TEXT,
    strength             TEXT,
    dosage_form          TEXT,
    route                TEXT,
    manufacturer         TEXT,
    atc_code             TEXT,
    indications          TEXT,
    contraindications    TEXT,
    dosage               TEXT,
    interactions         TEXT,
    side_effects         TEXT,
    source_url           TEXT NOT NULL,
    raw_html_path        TEXT,
    crawled_at           TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS staging.mims_vn_drug (
    id                   TEXT PRIMARY KEY,
    name                 TEXT NOT NULL,
    generic_name         TEXT,
    indications          TEXT,
    dosage               TEXT,
    contraindications    TEXT,
    interactions         TEXT,
    source_url           TEXT,
    crawled_at           TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS staging.retail_product (
    id                   TEXT NOT NULL,
    source_id            TEXT NOT NULL,  -- long_chau | pharmacity | an_khang
    name                 TEXT NOT NULL,
    price_vnd            BIGINT,
    image_url            TEXT,
    brand                TEXT,
    manufacturer         TEXT,
    package_size         TEXT,
    description          TEXT,
    source_url           TEXT,
    crawled_at           TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (source_id, id)
);
CREATE INDEX IF NOT EXISTS retail_product_name_trgm
    ON staging.retail_product USING GIN (name gin_trgm_ops);

-- =============================================================================
-- CURATED: after entity resolution, these feed Neo4j loader.
-- =============================================================================

CREATE TABLE IF NOT EXISTS curated.active_ingredient (
    inn_code    TEXT PRIMARY KEY,
    name_latin  TEXT NOT NULL,
    name_vi     TEXT,
    synonyms    TEXT[] DEFAULT '{}'
);

CREATE TABLE IF NOT EXISTS curated.drug (
    canonical_id         TEXT PRIMARY KEY,
    canonical_name       TEXT NOT NULL,
    registration_number  TEXT,
    is_prescription      BOOLEAN NOT NULL,
    status               TEXT NOT NULL DEFAULT 'active',
    atc_code             TEXT,
    dosage_form_code     TEXT,
    route_code           TEXT,
    manufacturer_code    TEXT,
    summary              TEXT,
    valid_from           DATE,
    valid_to             DATE,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS curated.drug_ingredient (
    canonical_id      TEXT NOT NULL REFERENCES curated.drug(canonical_id) ON DELETE CASCADE,
    inn_code          TEXT NOT NULL REFERENCES curated.active_ingredient(inn_code),
    strength_value    NUMERIC,
    strength_unit     TEXT,
    role              TEXT NOT NULL DEFAULT 'active',
    confidence        NUMERIC,
    PRIMARY KEY (canonical_id, inn_code)
);

CREATE TABLE IF NOT EXISTS curated.drug_indication (
    canonical_id  TEXT NOT NULL REFERENCES curated.drug(canonical_id) ON DELETE CASCADE,
    indication_code TEXT NOT NULL,
    evidence      TEXT,
    confidence    NUMERIC,
    source_id     TEXT NOT NULL,
    PRIMARY KEY (canonical_id, indication_code)
);

CREATE TABLE IF NOT EXISTS curated.drug_contraindication (
    canonical_id  TEXT NOT NULL REFERENCES curated.drug(canonical_id) ON DELETE CASCADE,
    contra_code   TEXT NOT NULL,
    severity      TEXT,
    source_id     TEXT NOT NULL,
    PRIMARY KEY (canonical_id, contra_code)
);

CREATE TABLE IF NOT EXISTS curated.product_to_drug (
    sku           TEXT PRIMARY KEY,
    canonical_id  TEXT NOT NULL REFERENCES curated.drug(canonical_id),
    confidence    NUMERIC NOT NULL,
    mapped_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    mapped_by     TEXT DEFAULT 'auto'
);

-- =============================================================================
-- OPS: review queues, LLM cache, audit log.
-- =============================================================================

CREATE TABLE IF NOT EXISTS ops.review_queue (
    id            BIGSERIAL PRIMARY KEY,
    entity_type   TEXT NOT NULL,       -- ingredient | atc | indication | product_map
    payload       JSONB NOT NULL,
    confidence    NUMERIC,
    status        TEXT NOT NULL DEFAULT 'pending',  -- pending | accepted | rejected | edited
    reviewer      TEXT,
    decided_at    TIMESTAMPTZ,
    notes         TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS review_queue_status ON ops.review_queue(status);

CREATE TABLE IF NOT EXISTS ops.llm_cache (
    prompt_hash   TEXT PRIMARY KEY,
    model         TEXT NOT NULL,
    prompt        TEXT NOT NULL,
    response      JSONB NOT NULL,
    tokens_in     INTEGER,
    tokens_out    INTEGER,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ops.audit_log (
    id                BIGSERIAL PRIMARY KEY,
    ts                TIMESTAMPTZ NOT NULL DEFAULT now(),
    user_id           TEXT NOT NULL,
    session_id        TEXT,
    input_text        TEXT NOT NULL,
    tools_called      JSONB NOT NULL DEFAULT '[]'::jsonb,
    tool_outputs_hash TEXT,
    output_text       TEXT,
    warnings          JSONB DEFAULT '[]'::jsonb,
    latency_ms        INTEGER
);
CREATE INDEX IF NOT EXISTS audit_log_user_ts ON ops.audit_log(user_id, ts DESC);

-- =============================================================================
-- Extensions
-- =============================================================================
CREATE EXTENSION IF NOT EXISTS pg_trgm;
