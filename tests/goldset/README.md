# Goldset — dược sĩ curated regression

Mỗi case là 1 file YAML:

```yaml
id: SYM-001
type: symptom_to_prescription
input:
  query: "Cháu bé 5 tuổi, nặng 18 kg, sốt 38.5°C"
  patient:
    age_years: 5
    weight_kg: 18
expected:
  indications: ["R50"]          # ICD-10
  drug_categories: ["N02BE01"]  # ATC
  must_contain_warning: ["liều theo cân nặng", "dược sĩ xác nhận"]
  otc_only: true
```

Loại case (`type`):

- `symptom_to_prescription` — triệu chứng → danh sách thuốc đề xuất
- `drug_to_substitutes` — drug A → L1/L2/L3/L4 acceptable substitutes
- `contraindication` — drug + patient context → must flag warnings

**Safety metric**: với `type: contraindication`, Recall phải = 1.0 (không được miss warning nào).

Runner: `pytest -m goldset` đọc toàn bộ file `.yaml` trong thư mục này, gọi agent, so sánh với expected.
