// Neo4j 5.x constraints and indexes for Pharmacy Knowledge Graph.
// Run once after `docker compose up neo4j`:
//   cypher-shell -u neo4j -p $NEO4J_PASSWORD -f schema/neo4j_constraints.cypher

// -----------------------------------------------------------------------------
// Uniqueness constraints (also creates underlying indexes)
// -----------------------------------------------------------------------------
CREATE CONSTRAINT product_sku        IF NOT EXISTS FOR (n:Product)              REQUIRE n.sku IS UNIQUE;
CREATE CONSTRAINT drug_canonical_id  IF NOT EXISTS FOR (n:Drug)                 REQUIRE n.canonical_id IS UNIQUE;
CREATE CONSTRAINT ingredient_inn     IF NOT EXISTS FOR (n:ActiveIngredient)     REQUIRE n.inn_code IS UNIQUE;
CREATE CONSTRAINT dosage_form_code   IF NOT EXISTS FOR (n:DosageForm)           REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT route_code         IF NOT EXISTS FOR (n:Route)                REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT atc_code           IF NOT EXISTS FOR (n:ATCClass)             REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT indication_code    IF NOT EXISTS FOR (n:Indication)           REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT symptom_code       IF NOT EXISTS FOR (n:Symptom)              REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT contra_code        IF NOT EXISTS FOR (n:Contraindication)     REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT tgroup_code        IF NOT EXISTS FOR (n:TherapeuticGroup)     REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT manufacturer_code  IF NOT EXISTS FOR (n:Manufacturer)         REQUIRE n.code IS UNIQUE;
CREATE CONSTRAINT template_id        IF NOT EXISTS FOR (n:PrescriptionTemplate) REQUIRE n.template_id IS UNIQUE;
CREATE CONSTRAINT source_id          IF NOT EXISTS FOR (n:Source)               REQUIRE n.source_id IS UNIQUE;
CREATE CONSTRAINT strength_key       IF NOT EXISTS FOR (n:Strength)             REQUIRE (n.value, n.unit) IS UNIQUE;

// -----------------------------------------------------------------------------
// Property existence / NOT NULL
// -----------------------------------------------------------------------------
CREATE CONSTRAINT drug_name_exists       IF NOT EXISTS FOR (n:Drug)       REQUIRE n.canonical_name IS NOT NULL;
CREATE CONSTRAINT drug_is_prescription   IF NOT EXISTS FOR (n:Drug)       REQUIRE n.is_prescription IS NOT NULL;
CREATE CONSTRAINT ingredient_name_latin  IF NOT EXISTS FOR (n:ActiveIngredient) REQUIRE n.name_latin IS NOT NULL;

// -----------------------------------------------------------------------------
// Lookup indexes (non-unique, for search)
// -----------------------------------------------------------------------------
CREATE INDEX product_name         IF NOT EXISTS FOR (n:Product)          ON (n.name);
CREATE INDEX drug_name            IF NOT EXISTS FOR (n:Drug)             ON (n.canonical_name);
CREATE INDEX drug_reg_number      IF NOT EXISTS FOR (n:Drug)             ON (n.registration_number);
CREATE INDEX drug_status          IF NOT EXISTS FOR (n:Drug)             ON (n.status);
CREATE INDEX ingredient_name_vi   IF NOT EXISTS FOR (n:ActiveIngredient) ON (n.name_vi);
CREATE INDEX atc_level            IF NOT EXISTS FOR (n:ATCClass)         ON (n.level);
CREATE INDEX symptom_name_vi      IF NOT EXISTS FOR (n:Symptom)          ON (n.name_vi);
CREATE INDEX indication_name_vi   IF NOT EXISTS FOR (n:Indication)       ON (n.name_vi);

// -----------------------------------------------------------------------------
// Full-text indexes (Vietnamese search)
// -----------------------------------------------------------------------------
CREATE FULLTEXT INDEX ft_product_name   IF NOT EXISTS FOR (n:Product)          ON EACH [n.name];
CREATE FULLTEXT INDEX ft_drug_name      IF NOT EXISTS FOR (n:Drug)             ON EACH [n.canonical_name, n.summary];
CREATE FULLTEXT INDEX ft_symptom        IF NOT EXISTS FOR (n:Symptom)          ON EACH [n.name_vi, n.synonyms];
CREATE FULLTEXT INDEX ft_indication     IF NOT EXISTS FOR (n:Indication)       ON EACH [n.name_vi, n.name_en, n.description];
CREATE FULLTEXT INDEX ft_ingredient     IF NOT EXISTS FOR (n:ActiveIngredient) ON EACH [n.name_latin, n.name_vi, n.synonyms];

// -----------------------------------------------------------------------------
// Vector indexes (Neo4j 5.11+) — dimension = 3072 for text-embedding-3-large
// -----------------------------------------------------------------------------
CREATE VECTOR INDEX drug_embedding      IF NOT EXISTS FOR (n:Drug)       ON (n.embedding)
  OPTIONS {indexConfig: {`vector.dimensions`: 3072, `vector.similarity_function`: 'cosine'}};

CREATE VECTOR INDEX indication_embedding IF NOT EXISTS FOR (n:Indication) ON (n.embedding)
  OPTIONS {indexConfig: {`vector.dimensions`: 3072, `vector.similarity_function`: 'cosine'}};

CREATE VECTOR INDEX symptom_embedding   IF NOT EXISTS FOR (n:Symptom)    ON (n.embedding)
  OPTIONS {indexConfig: {`vector.dimensions`: 3072, `vector.similarity_function`: 'cosine'}};

// -----------------------------------------------------------------------------
// Seed: Sources (precedence order for conflict resolution)
// -----------------------------------------------------------------------------
MERGE (s:Source {source_id: 'dav_gov_vn'})   SET s.name = 'Cục Quản lý Dược',         s.url = 'https://dav.gov.vn',                 s.precedence = 100;
MERGE (s:Source {source_id: 'drugbank_vn'})  SET s.name = 'Drugbank.vn',               s.url = 'https://drugbank.vn',                s.precedence = 80;
MERGE (s:Source {source_id: 'duoc_thu_qg'})  SET s.name = 'Dược Thư Quốc Gia',         s.url = 'https://duocthu.vn',                 s.precedence = 70;
MERGE (s:Source {source_id: 'mims_vn'})      SET s.name = 'MIMS Vietnam',              s.url = 'https://www.mims.com/vietnam',       s.precedence = 60;
MERGE (s:Source {source_id: 'pubmed'})       SET s.name = 'PubMed',                    s.url = 'https://pubmed.ncbi.nlm.nih.gov',    s.precedence = 55;
MERGE (s:Source {source_id: 'long_chau'})    SET s.name = 'Nhà thuốc Long Châu',       s.url = 'https://nhathuoclongchau.com.vn',    s.precedence = 30;
MERGE (s:Source {source_id: 'pharmacity'})   SET s.name = 'Pharmacity',                s.url = 'https://www.pharmacity.vn',          s.precedence = 30;
MERGE (s:Source {source_id: 'an_khang'})     SET s.name = 'Nhà thuốc An Khang',        s.url = 'https://nhathuocankhang.com',        s.precedence = 30;
MERGE (s:Source {source_id: 'merchant'})     SET s.name = 'Merchant SKU catalog',      s.url = 'internal',                           s.precedence = 90;
