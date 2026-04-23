# Pharmacy Knowledge Graph + AI Agent

Knowledge Graph + AI Agent hỗ trợ nhân viên nhà thuốc tại Việt Nam: tra cứu đơn thuốc kê sẵn, gợi ý đơn thuốc theo triệu chứng, tìm thuốc thay thế tương đương (hoạt chất / liều / công năng).

- **Stack**: Python 3.11 · Neo4j 5 · Postgres 16 · OpenAI (GPT-4o + text-embedding-3-large) · FastAPI · LangGraph · Streamlit
- **Quy mô MVP**: < 1,000 SKU, 1 nhà thuốc đơn lẻ
- **Timeline**: 8–12 tuần tới production

---

## Bản thiết kế đầy đủ

- [`docs/design.md`](docs/design.md) — phương pháp luận + 6 phase triển khai
- [`docs/ontology.md`](docs/ontology.md) — entities, relationships, Cypher examples
- [`docs/data-sources.md`](docs/data-sources.md) — nguồn dữ liệu + precedence
- [`docs/legal-compliance.md`](docs/legal-compliance.md) — NĐ 54/2017, Luật Dược, PDPL
- [`schema/ontology.yaml`](schema/ontology.yaml) — ontology chính thức
- [`schema/neo4j_constraints.cypher`](schema/neo4j_constraints.cypher) — constraints + vector indexes
- [`schema/postgres_staging.sql`](schema/postgres_staging.sql) — staging / curated / ops schemas

## Tóm tắt 4 tầng "thuốc tương đương"

| Tầng | Tiêu chí | Hành động |
|---|---|---|
| **L1** Bioequivalent | Cùng hoạt chất + hàm lượng + dạng + đường dùng | Auto-suggest |
| **L2** Pharmaceutical | Cùng hoạt chất + hàm lượng, khác dạng | Suggest + cảnh báo đổi dạng |
| **L3** Therapeutic | Cùng ATC L5, hoặc L4 + overlap chỉ định ≥ 80% | Cần dược sĩ xác nhận |
| **L4** Clinical | Cùng triệu chứng đích, khác hoạt chất | OTC only; ETC cần HITL |

## Quick start (dev)

```bash
cp .env.example .env           # điền OPENAI_API_KEY
make up                        # Neo4j + Postgres (Docker)
make install                   # Python deps
make init-schema               # áp constraints + DDL
make ingest                    # (Phase 2) crawl dav_gov_vn, drugbank_vn, retail sites
make normalize                 # (Phase 3) entity resolution + NER
make load derive embed         # (Phase 4) load + derive edges + embeddings
make review                    # (Phase 3) Streamlit HITL cho dược sĩ
make serve                     # (Phase 5) FastAPI /chat
make goldset                   # (Phase 6) regression theo goldset
```

## Kiến trúc

```
                              ┌────────────────┐
                              │  Merchant POS  │   (SKU, giá, tồn kho)
                              └────────┬───────┘
                                       │ CSV/Excel
                                       ▼
┌─────────────────────┐   raw HTML   ┌──────────────┐   curated    ┌──────────┐
│  Crawlers           │─────────────▶│  Postgres    │─────────────▶│  Neo4j   │
│  (dav_gov_vn,       │              │  staging/    │              │  KG      │
│   drugbank_vn,      │              │  curated/    │              │          │
│   long_chau, ...)   │              │  ops         │              │          │
└─────────────────────┘              └──────┬───────┘              └────┬─────┘
                                            │                           │
                                            ▼                           │
                                     ┌─────────────┐                    │
                                     │  Streamlit  │◀──HITL queue──────┘
                                     │  (dược sĩ)  │
                                     └─────────────┘
                                            │
                 ┌──────────────┐    ┌──────▼────────┐   ┌───────────┐
                 │  Nhân viên   │───▶│  FastAPI      │──▶│  OpenAI   │
                 │  bán hàng    │◀───│  + LangGraph  │◀──│  GPT-4o   │
                 └──────────────┘    │  agent        │   └───────────┘
                                     └───────────────┘
                                            │
                                            ▼
                                     ┌──────────────┐
                                     │  audit_log   │
                                     └──────────────┘
```

## Cấu trúc repo

```
src/
  pipelines/
    crawlers/         # 1 file per source
    normalize/        # ingredient/ATC/indication resolvers + dedup
    review/           # Streamlit HITL app
  graph/              # loader, derive_edges, embeddings
  agent/              # tools, guardrails, graph_agent (LangGraph)
  api/                # FastAPI
  common/             # settings, neo4j_client
schema/               # ontology.yaml, cypher, sql
docs/                 # design, ontology, data-sources, legal-compliance
tests/
  unit/
  integration/
  goldset/            # dược sĩ curated regression
data/                 # raw/staging/curated (gitignored)
```

## Trạng thái

🟩 **Phase 1 — Foundation**: repo skeleton, schema, docs, docker-compose ✅ (file này)
🟨 Phase 2 — Ingestion (Tuần 2–4)
🟨 Phase 3 — Entity Resolution & NER (Tuần 4–6)
🟨 Phase 4 — Graph Construction (Tuần 5–7)
🟨 Phase 5 — AI Agent (Tuần 7–10)
🟨 Phase 6 — Evaluation + Deploy (Tuần 10–12)

## Lưu ý pháp lý

Công cụ này **chỉ hỗ trợ nhân viên tra cứu** và **không thay thế chẩn đoán/tư vấn của bác sĩ/dược sĩ**. Thuốc kê đơn phải có đơn của bác sĩ (NĐ 54/2017/NĐ-CP). Xem [`docs/legal-compliance.md`](docs/legal-compliance.md).
