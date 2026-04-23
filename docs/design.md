# Pharmacy Knowledge Graph + AI Agent — Bản thiết kế

> **Mục tiêu**: Hỗ trợ nhân viên bán hàng của nhà thuốc (merchant) tra cứu nhanh đơn thuốc kê sẵn, gợi ý đơn thuốc theo triệu chứng, và tìm thuốc thay thế tương đương dựa trên một Knowledge Graph (KG) được xây dựng từ dữ liệu nội bộ + dữ liệu công khai tại Việt Nam.

- **Quy mô**: < 1,000 SKU (1 nhà thuốc đơn lẻ)
- **Stack**: Python 3.11 + Neo4j 5 + Postgres 16 + OpenAI (GPT-4o + text-embedding-3-large) + FastAPI + LangGraph
- **Timeline**: 8–12 tuần tới production cho 1 nhà thuốc

---

## A. Phương pháp luận

### A.1 Ontology & Schema

Ontology chính thức: [`schema/ontology.yaml`](../schema/ontology.yaml).

**Node chính:** `Product` (SKU merchant) → `Drug` (canonical) → `ActiveIngredient` + `Strength` + `DosageForm` + `Route` + `ATCClass` + `Manufacturer`. Các node phụ trợ: `Indication` (gắn ICD-10), `Symptom` (có synonyms dân gian), `Contraindication`, `TherapeuticGroup`, `PrescriptionTemplate`, `Source`.

**Relationship chính:** `IS_INSTANCE_OF`, `CONTAINS_INGREDIENT`, `HAS_FORM`, `BELONGS_TO_ATC`, `TREATS`, `PRESENTS_AS`, `CONTRAINDICATED_WITH`, `INTERACTS_WITH`, `EQUIVALENT_TO` (derived), `SUBSTITUTE_FOR` (derived), `INCLUDES` (template→drug), `DERIVED_FROM` (mọi fact trace về Source).

### A.2 Định nghĩa "Thuốc tương đương" — 4 tầng

| Tầng | Tên | Tiêu chí | Hành động gợi ý |
|---|---|---|---|
| **L1** | Bioequivalent | Cùng hoạt chất + hàm lượng + dạng bào chế + đường dùng | Auto-suggest, score = 1.0 |
| **L2** | Pharmaceutical equivalent | Cùng hoạt chất + hàm lượng, khác dạng | Suggest + cảnh báo đổi dạng |
| **L3** | Therapeutic equivalent | Cùng ATC L5, hoặc ATC L4 + overlap chỉ định ≥ 80% | Suggest + yêu cầu dược sĩ xác nhận |
| **L4** | Clinical substitute | Khác hoạt chất, cùng triệu chứng đích | **Chỉ OTC**; ETC cần HITL |

Score và rationale lưu ngay trên edge `EQUIVALENT_TO` / `SUBSTITUTE_FOR` để agent giải thích được.

### A.3 Data Quality Framework

- **Provenance**: mọi node/edge có `source_id`, `crawled_at`, `extractor_version`, `confidence`.
- **Conflict resolution** theo precedence: `dav_gov_vn` (100) > `merchant` (90) > `drugbank_vn` (80) > `duoc_thu_qg` (70) > `mims_vn` (60) > retail (30).
- **Versioning**: thuốc bị rút SĐK → `status = withdrawn` (không xoá), agent sẽ cảnh báo.
- **Confidence bucketing**: ≥ 0.9 auto-accept, 0.6–0.9 vào `ops.review_queue` cho dược sĩ HITL, < 0.6 reject.

### A.4 NER / Relation Extraction tiếng Việt

- **Hoạt chất**: seed dictionary ~500 INN + Levenshtein (≥0.85) + GPT-4o fallback với JSON structured output.
- **Triệu chứng**: GPT-4o few-shot map tên dân gian ("nóng sốt" → R50 "Sốt, không đặc hiệu"); tuỳ chọn fine-tune PhoBERT Phase 6.
- **Chỉ định/chống chỉ định**: trích từ trường `indications`/`contraindications` của nguồn + normalize sang ICD-10.
- **Mọi LLM call**: temperature=0, JSON schema (pydantic), cache trong `ops.llm_cache`.

### A.5 Evaluation

Gold set 150–200 cases do dược sĩ cộng tác curate (`tests/goldset/*.yaml`):

- 50 case `symptom → OTC prescription`
- 50 case `drug A → substitutes chấp nhận được` (phân loại L1..L4)
- 50 case `contraindication` (thai phụ, trẻ em, suy gan/thận)

**Metrics đạt yêu cầu:** `Recall@5 ≥ 0.85` thuốc thay thế, `Precision@1 ≥ 0.80` chỉ định chính, **`Safety Recall = 1.0`** với contraindication (zero false-negative).

---

## B. Triển khai — 6 Phase × 8–12 tuần

### Phase 1 — Foundation (Tuần 1–2)

- Repo skeleton `src/{pipelines,graph,agent,api,common}` + `tests` + `schema` + `docs`.
- Docker Compose: `neo4j` (:7474/:7687), `postgres` (:5432), `qdrant` (:6333, tuỳ chọn), `prefect` (:4200), `app`.
- Apply `schema/neo4j_constraints.cypher` và `schema/postgres_staging.sql`.
- CI: ruff + mypy + pytest smoke.

### Phase 2 — Data Ingestion (Tuần 2–4)

Mỗi nguồn = 1 Scrapy spider/Playwright script dưới `src/pipelines/crawlers/`:

- `dav_gov_vn.py` — source of truth (SĐK, hoạt chất, ATC, is_prescription).
- `drugbank_vn.py` — chỉ định, chống chỉ định, liều chi tiết.
- `mims_vn.py` — tương tác (kiểm ToS trước khi crawl).
- `long_chau.py`, `pharmacity.py`, `an_khang.py` — giá, hình, SKU mapping.
- `pubmed.py` — abstract cho hoạt chất MVP (optional Phase 6).

**Chính sách crawl:** tôn trọng robots.txt, rate ≤ 1 req/s/host, User-Agent minh bạch, lưu raw HTML `data/raw/<source>/<date>/<id>.html`, parsed rows vào `staging.*`. Prefect schedule: daily `ingest_<source>`, weekly `ingest_all` full refresh.

### Phase 3 — Entity Resolution & NER (Tuần 4–6)

Pipelines `src/pipelines/normalize/`:

1. `ingredient_resolver.py`: staging → `curated.active_ingredient` + `curated.drug_ingredient`.
2. `atc_classifier.py`: dùng ATC có sẵn; nếu thiếu → LLM top-3 + HITL.
3. `indication_mapper.py`: chỉ định tự do → ICD-10 `Indication`.
4. `product_deduper.py`: fuzzy-match hoạt chất+hàm lượng+dạng+manufacturer → `Drug` canonical.
5. `src/pipelines/review/app.py` (Streamlit): dược sĩ duyệt queue confidence 0.6–0.9.

### Phase 4 — Graph Construction (Tuần 5–7)

- `src/graph/loader.py`: load `curated.*` → Neo4j qua `UNWIND + MERGE` (idempotent).
- `src/graph/derive_edges.py`: compute `EQUIVALENT_TO` (L1/L2) + `SUBSTITUTE_FOR` (L3/L4) bằng Cypher + APOC. Lưu score + rationale.
- `src/graph/embeddings.py`: embed `Drug.summary`, `Indication.description`, `Symptom.name+synonyms` với `text-embedding-3-large` (3072 dims) → Neo4j vector index.

### Phase 5 — AI Agent (Tuần 7–10)

**Framework:** LangGraph (state machine, audit tốt hơn ReAct). OpenAI GPT-4o với strict JSON schema.

**Agent state:** `{user_query, extracted_symptoms, patient_context, candidate_drugs, warnings, tool_trace[], final_response}`.

**Tools** (`src/agent/tools.py` — Cypher/vector, LLM **không** được sinh fact về thuốc):

- `search_symptom(text)` — hybrid vector + keyword.
- `find_drugs_for_indication(indication_id, otc_only)`.
- `find_equivalent_drugs(drug_id, min_level, max_level)`.
- `check_contraindication(drug_id, patient: {age, weight, pregnancy, conditions[]})`.
- `get_prescription_template(indication_ids, patient)`.
- `check_stock(sku)` (stub, tích hợp POS Phase 6).
- `explain_path(drug_a, drug_b)` — trả về KG path.

**Guardrails** (`src/agent/guardrails.py`):

- Strict GraphRAG: mỗi claim về thuốc phải resolve về `drug_id`.
- Bắt buộc age/weight cho tư vấn trẻ em; thiếu → hỏi lại.
- Auto-append disclaimer: "Chỉ hỗ trợ nhân viên; cần dược sĩ xác nhận (NĐ 54/2017)".
- Mọi turn ghi vào `ops.audit_log`.

**UI:** FastAPI `/chat` streaming + Next.js chat page + audit log page. Phase 6 thêm Zalo OA.

### Phase 6 — Evaluation, Deploy, Ops (Tuần 10–12)

- Tune cho tới khi goldset đạt ngưỡng (A.5).
- Deploy VPS 4 vCPU / 8GB RAM, Docker Compose + Caddy + TLS.
- Neo4j dump daily → S3-compatible.
- Observability: Prometheus + Grafana (metrics), Loki (logs), Telegram alerts.
- CI/CD: GitHub Actions → staging tự động, prod manual approval.

---

## C. Critical Files

| Path | Vai trò |
|---|---|
| `schema/ontology.yaml` | Định nghĩa entities + relationships chính thức |
| `schema/neo4j_constraints.cypher` | Constraints + vector indexes + seed Sources |
| `schema/postgres_staging.sql` | Staging / curated / ops schemas |
| `src/pipelines/crawlers/*.py` | Mỗi nguồn 1 spider |
| `src/pipelines/normalize/*.py` | ER + NER + ATC + dedup |
| `src/pipelines/review/app.py` | Streamlit HITL |
| `src/graph/loader.py` + `derive_edges.py` + `embeddings.py` | Load + derive + embed |
| `src/agent/{tools,guardrails,graph_agent}.py` | Agent core |
| `src/api/main.py` | FastAPI chat + audit endpoints |
| `tests/goldset/test_goldset.py` | Regression suite theo goldset dược sĩ |

---

## D. Rủi ro & Mitigation

| Rủi ro | Mitigation |
|---|---|
| Tư vấn sai → vi phạm NĐ 54/2017/NĐ-CP | Disclaimer, HITL cho ETC, audit log, dược sĩ ký off goldset. Xem `docs/legal-compliance.md`. |
| Crawler bị block / đổi ToS | Multi-source fallback; ưu tiên `dav.gov.vn` (official); snapshot offline. |
| LLM hallucinate hoạt chất/liều | **Strict GraphRAG**: LLM chỉ diễn giải tool output, không sinh fact; regression goldset chạy mỗi PR. |
| Data outdated (SĐK rút) | Weekly ingest `dav.gov.vn`, diff → auto `status=withdrawn`. |
| Scope creep | MVP = OTC + ETC phổ biến (giảm đau, cảm cúm, tiêu hoá, dị ứng). Out-of-scope: nhi <2 tuổi, tương tác >3 thuốc, thuốc tiêm chuyên khoa. |
| Dược sĩ HITL thiếu bandwidth | Contract 20h + SLA review <48h; fallback auto-accept confidence ≥ 0.95. |
| Chi phí OpenAI | Cache embedding + JSON response; dự toán <$200/tháng cho <1k SKU. |

---

## E. Verification (smoke test end-to-end)

```bash
make up                                                  # Neo4j :7474, Postgres, Qdrant
make init-schema                                         # apply cypher + sql
python -m src.pipelines.crawlers.drugbank_vn --limit 50
psql -c "select count(*) from staging.drugbank_vn_drug"  # expect 50
python -m src.pipelines.normalize.ingredient_resolver --source drugbank_vn
python -m src.graph.loader --sources drugbank_vn,dav_gov_vn,merchant
python -m src.graph.derive_edges
cypher-shell "MATCH (:Drug)-[:EQUIVALENT_TO]->(:Drug) RETURN count(*)"  # > 0
pytest tests/goldset/ -v                                 # pass ≥ 85%, safety 100%
make serve                                               # FastAPI + UI :8000
```

**Manual test:** "Cháu bé 5 tuổi, nặng 18kg, sốt 38.5°C" → agent trả về Paracetamol siro 250mg/5ml liều 10–15 mg/kg kèm disclaimer; `ops.audit_log` có entry với `tool_trace` đầy đủ.

**Definition of Done cho MVP (cuối tuần 12):** goldset ≥ 85% / safety 100%; 1 nhà thuốc pilot dùng ≥ 2 tuần; ≥ 100 SKU được map; audit + backup hoạt động; dược sĩ ký off.
