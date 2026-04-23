# Ontology — Pharmacy Knowledge Graph

File chính thức: [`schema/ontology.yaml`](../schema/ontology.yaml). Tài liệu này mô tả rationale và ví dụ Cypher.

## 1. Phân tách `Product` vs `Drug`

- `Product` = một SKU cụ thể trong kho của merchant (có giá, tồn kho, barcode).
- `Drug` = thực thể thuốc chuẩn hoá sau entity resolution.

Nhiều `Product` có thể cùng map về 1 `Drug` (ví dụ cùng là Paracetamol 500mg viên nén, khác nhà sản xuất) qua `(:Product)-[:IS_INSTANCE_OF]->(:Drug)`. Điều này cho phép:

- Hỏi "còn thuốc gì thay thế?" → trả về các `Product` cùng `Drug` canonical hoặc tương đương L1/L2.
- Tích hợp POS để `check_stock(sku)` nhanh chóng.

## 2. Chuỗi cấu thành thuốc

```
(:Drug)-[:CONTAINS_INGREDIENT {strength_value, strength_unit}]->(:ActiveIngredient)
(:Drug)-[:HAS_FORM]->(:DosageForm)
(:Drug)-[:HAS_ROUTE]->(:Route)
(:Drug)-[:BELONGS_TO_ATC]->(:ATCClass)
(:Drug)-[:MANUFACTURED_BY]->(:Manufacturer)
```

`Strength` được gắn trực tiếp vào relationship (property) thay vì node riêng để giảm số hop khi query L1 equivalence.

## 3. ATC hierarchy

`ATCClass` có 5 level. Ta lưu thành cây:

```cypher
(:ATCClass {code:'N', level:1, name_vi:'Hệ thần kinh'})
  -[:ATC_PARENT_OF]->
(:ATCClass {code:'N02', level:2})
  -[:ATC_PARENT_OF]->
(:ATCClass {code:'N02B', level:3})
  -[:ATC_PARENT_OF]->
(:ATCClass {code:'N02BE', level:4})
  -[:ATC_PARENT_OF]->
(:ATCClass {code:'N02BE01', level:5})  // Paracetamol
```

Truy vấn "cùng nhóm điều trị L4" = tìm ancestor chung ở level 4.

## 4. Indication vs Symptom

- `Indication`: chỉ định điều trị chính thức, có `ICD-10` code khi có thể (VD `J00` "Viêm mũi họng cấp").
- `Symptom`: triệu chứng nhân viên/khách hàng mô tả bằng ngôn ngữ đời thường (VD "nghẹt mũi").
- `(:Indication)-[:PRESENTS_AS]->(:Symptom)` cho phép user search bằng ngôn ngữ tự nhiên rồi hop sang indication để tìm thuốc.

## 5. Derived edges: EQUIVALENT_TO & SUBSTITUTE_FOR

Các cạnh này **không** đến trực tiếp từ nguồn crawl — được tính bởi `src/graph/derive_edges.py` (chạy sau mỗi lần load). Chi tiết tầng L1–L4 xem [design.md §A.2](design.md).

**Ví dụ Cypher derive L1 (bioequivalent):**

```cypher
MATCH (a:Drug)-[ra:CONTAINS_INGREDIENT {role:'active'}]->(i:ActiveIngredient),
      (b:Drug)-[rb:CONTAINS_INGREDIENT {role:'active'}]->(i)
WHERE a.canonical_id < b.canonical_id
  AND ra.strength_value = rb.strength_value
  AND ra.strength_unit  = rb.strength_unit
MATCH (a)-[:HAS_FORM]->(f:DosageForm)<-[:HAS_FORM]-(b)
MATCH (a)-[:HAS_ROUTE]->(r:Route)<-[:HAS_ROUTE]-(b)
MERGE (a)-[e:EQUIVALENT_TO {level:'L1_bioequivalent'}]->(b)
  SET e.score = 1.0, e.computed_at = datetime();
```

**Ví dụ Cypher derive L3 (therapeutic, ATC L5 hoặc L4 + Jaccard chỉ định):**

```cypher
MATCH (a:Drug)-[:BELONGS_TO_ATC]->(atc:ATCClass {level:5})<-[:BELONGS_TO_ATC]-(b:Drug)
WHERE a.canonical_id < b.canonical_id
WITH a, b, 1.0 AS atc_proximity
OPTIONAL MATCH (a)-[:TREATS]->(ind:Indication)<-[:TREATS]-(b)
WITH a, b, atc_proximity, count(DISTINCT ind) AS overlap
OPTIONAL MATCH (a)-[:TREATS]->(ia:Indication) WITH a, b, atc_proximity, overlap, count(ia) AS ca
OPTIONAL MATCH (b)-[:TREATS]->(ib:Indication) WITH a, b, atc_proximity, overlap, ca, count(ib) AS cb
WITH a, b, atc_proximity,
     CASE WHEN (ca + cb - overlap) = 0 THEN 0.0
          ELSE toFloat(overlap) / (ca + cb - overlap) END AS jaccard
MERGE (a)-[s:SUBSTITUTE_FOR {level:'L3_therapeutic'}]->(b)
  SET s.score = 0.5 * atc_proximity + 0.5 * jaccard,
      s.indication_overlap = jaccard,
      s.atc_proximity = atc_proximity,
      s.rationale = 'Same ATC L5',
      s.computed_at = datetime();
```

## 6. Provenance (DERIVED_FROM)

Mỗi fact extract từ nguồn ngoài có quan hệ `DERIVED_FROM` đến `Source`:

```cypher
MATCH (d:Drug {canonical_id:'...'})-[t:TREATS]->(i:Indication)
MATCH (s:Source {source_id:'drugbank_vn'})
MERGE (t)-[:DERIVED_FROM]->(s)
  ON CREATE SET t.crawled_at = datetime(), t.extractor_version = '0.1.0';
```

> Neo4j 5 hỗ trợ relationship chỉ đi từ node → node. Để provenance cho edge, ta lưu property `source_id` + `crawled_at` + `extractor_version` **trên chính edge**; `DERIVED_FROM` được tạo thành node trung gian chỉ khi cần lineage phức tạp (ví dụ 1 fact có nhiều nguồn — lưu thành node `EvidenceRecord`).

## 7. Mở rộng tương lai

- `:Patient` (anonymized): lưu lịch sử mua thuốc để gợi ý cá nhân hoá (cần đồng ý + PDPL compliance).
- `:AdverseEvent`: pharmacovigilance.
- `:Price` time-series: phân tích giá.
