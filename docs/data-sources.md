# Data Sources

Danh sách nguồn dữ liệu dùng để xây Knowledge Graph. **Precedence** (mức ưu tiên khi có conflict) được seed vào node `:Source` trong `schema/neo4j_constraints.cypher`.

| source_id | Tên | URL | Precedence | Loại dữ liệu chính | Ghi chú pháp lý/ToS |
|---|---|---|---|---|---|
| `merchant` | Danh mục SKU nội bộ | internal | 90 | SKU, giá, tồn, SĐK, mô tả công dụng | Dữ liệu nội bộ, không share |
| `dav_gov_vn` | Cục Quản lý Dược | [dav.gov.vn](https://dav.gov.vn), [dichvucong.dav.gov.vn/congbothuoc](https://dichvucong.dav.gov.vn/congbothuoc) | **100** | SĐK, hoạt chất, ATC, is_prescription, status cấp phép | Dữ liệu công khai chính thức. Luôn là source of truth. |
| `drugbank_vn` | Drugbank.vn (Bộ Y Tế) | [drugbank.vn](https://drugbank.vn) | 80 | Chỉ định, chống chỉ định, liều dùng, tương tác, tác dụng phụ | Công khai. Tôn trọng robots.txt, rate ≤ 1 req/s. |
| `duoc_thu_qg` | Dược Thư Quốc Gia Việt Nam | [duocthu.vn](https://duocthu.vn) | 70 | Chuyên luận thuốc, liều lâm sàng chi tiết | Kiểm tra license trước khi crawl/cache. |
| `mims_vn` | MIMS Vietnam | [mims.com/vietnam](https://www.mims.com/vietnam) | 60 | Tương tác, liều theo chỉ định, cảnh báo | **Yêu cầu tài khoản chuyên môn**. Kiểm ToS kỹ trước khi crawl. Có thể dùng manual export thay thế. |
| `pubmed` | PubMed/NLM | [pubmed.ncbi.nlm.nih.gov](https://pubmed.ncbi.nlm.nih.gov) | 55 | Abstract nghiên cứu về hoạt chất | Public, có E-utilities API miễn phí. |
| `long_chau` | Nhà thuốc Long Châu | [nhathuoclongchau.com.vn](https://nhathuoclongchau.com.vn) | 30 | Tên thương mại, giá bán lẻ, hình ảnh | Crawl thận trọng. Chỉ public listing, không user data. |
| `pharmacity` | Pharmacity | [pharmacity.vn](https://www.pharmacity.vn) | 30 | Tên, giá, SKU | Như trên. |
| `an_khang` | An Khang | [nhathuocankhang.com](https://nhathuocankhang.com) | 30 | Tên, giá, SKU | Như trên. |

## Nguyên tắc crawl

1. **Robots.txt**: luôn check và respect.
2. **Rate limit**: mặc định 1 request/giây/host; giảm tiếp nếu site chậm.
3. **User-Agent minh bạch**: `PharmacyKGBuilder/0.1 (contact: <merchant-email>)`.
4. **Raw HTML được lưu** vào `data/raw/<source>/<YYYY-MM-DD>/<id>.html` để có thể re-parse khi schema thay đổi mà không cần re-crawl.
5. **Staging table** trong Postgres (`staging.<source>_*`) lưu parsed rows với `crawled_at`, `source_url`, `raw_html_path`.
6. **Prefect schedule**: mỗi source có flow `ingest_<source>` chạy daily; `ingest_all` weekly full refresh.
7. **Diff detection**: mỗi lần ingest diff với lần trước; thuốc có `status` thay đổi → cập nhật `curated.drug.status`.

## Cách thêm nguồn mới

1. Viết spider `src/pipelines/crawlers/<source>.py` implement `BaseCrawler`.
2. Tạo bảng `staging.<source>_*` trong `schema/postgres_staging.sql`.
3. Thêm entry vào bảng precedence trong `schema/neo4j_constraints.cypher`.
4. Cập nhật `src/pipelines/normalize/` để đọc từ staging mới.
5. Thêm docs entry vào file này.
6. Viết integration test với 1 fixture HTML đại diện.

## Ưu tiên xây trước

1. **`dav_gov_vn`** — source of truth, không có không được.
2. **`merchant`** — parser Excel/CSV cho catalog hiện có.
3. **`drugbank_vn`** — bổ sung chỉ định/liều.
4. Sau đó: retail (`long_chau`, `pharmacity`, `an_khang`) cho SKU mapping.
5. **Cuối cùng** (nếu còn thời gian): `mims_vn`, `duoc_thu_qg`, `pubmed`.
