# Legal & Compliance

AI agent tư vấn thuốc tại Việt Nam phải tuân thủ khung pháp lý dược. Bản thiết kế này có các guardrail bắt buộc để giảm rủi ro pháp lý và bảo vệ người dùng cuối.

## 1. Khung pháp lý tham chiếu

| Văn bản | Nội dung liên quan |
|---|---|
| **Luật Dược 2016 (số 105/2016/QH13)** | Kinh doanh dược, trách nhiệm nhà thuốc, quyền tư vấn của dược sĩ có chứng chỉ hành nghề. |
| **Nghị định 54/2017/NĐ-CP** | Quy định chi tiết Luật Dược — đặc biệt bán thuốc kê đơn (ETC) **phải có đơn của bác sĩ**. |
| **Thông tư 07/2017/TT-BYT** | Danh mục thuốc không kê đơn (OTC). |
| **Thông tư 52/2017/TT-BYT** | Kê đơn thuốc, giới hạn kê đơn ngoại trú. |
| **Luật Khám chữa bệnh 2023 (số 15/2023/QH15)** | Ranh giới giữa tư vấn dược và khám chữa bệnh. AI **không được** chẩn đoán. |
| **Nghị định 13/2023/NĐ-CP về Bảo vệ dữ liệu cá nhân (PDPL)** | Xử lý dữ liệu khách hàng, audit log, consent. |

## 2. Ranh giới sản phẩm

| Được phép | Không được phép |
|---|---|
| Tra cứu thuốc theo tên thương mại / hoạt chất / SĐK | Chẩn đoán bệnh (ví dụ: "bạn bị viêm phế quản") |
| Gợi ý **thuốc OTC** theo triệu chứng cho nhân viên bán hàng | Bán thuốc **ETC** mà không có đơn bác sĩ |
| Tra cứu đơn thuốc mẫu đã được dược sĩ ký off | Tự sinh đơn thuốc ETC cho khách hàng không có bác sĩ |
| Tìm thuốc tương đương L1/L2 (cùng hoạt chất) | Thay thế thuốc ETC mà không có xác nhận dược sĩ |
| Cảnh báo chống chỉ định, tương tác | Khẳng định điều trị khỏi bệnh |

## 3. Guardrails kỹ thuật bắt buộc

Cài đặt trong `src/agent/guardrails.py`:

1. **Disclaimer bắt buộc** append vào mọi response:
   > "⚠️ Thông tin chỉ hỗ trợ nhân viên tra cứu, **không thay thế chẩn đoán hoặc tư vấn của bác sĩ/dược sĩ**. Thuốc kê đơn phải có đơn của bác sĩ (NĐ 54/2017/NĐ-CP)."

2. **Strict GraphRAG**: agent chỉ diễn giải kết quả từ tool; mọi tên thuốc/hoạt chất/liều trong response phải resolve được về `drug_id` trong KG. LLM **không** được dùng "world knowledge" để đưa ra fact.

3. **Flag ETC**: khi trả về `Drug.is_prescription = true`, bắt buộc kèm:
   - Badge "⚕️ Thuốc kê đơn — cần đơn bác sĩ"
   - Block auto-suggest nếu patient context thiếu thông tin đơn

4. **Nhi khoa**: câu hỏi có dấu hiệu trẻ em (< 18 tuổi) mà thiếu `age` và `weight` → agent bắt buộc hỏi lại, không trả lời liều.

5. **Thai phụ / cho con bú**: check_contraindication phải luôn được gọi khi có dấu hiệu; pregnancy category C/D/X → cảnh báo rõ.

6. **Audit log** (`ops.audit_log`): mọi turn ghi `user_id`, `session_id`, `input_text`, `tools_called`, `tool_outputs_hash`, `output_text`, `warnings[]`, `latency_ms`. Retention ≥ 2 năm theo yêu cầu ngành.

7. **Rate limit**: mỗi user ≤ N requests/phút để tránh abuse.

## 4. Human-in-the-loop (HITL)

- **Goldset** (`tests/goldset/*.yaml`) phải được dược sĩ có CCHN **ký off** trước khi deploy.
- **Review queue** (`ops.review_queue`) cho mapping confidence 0.6–0.9: dược sĩ duyệt trong Streamlit app.
- **Escalation**: agent có tool `escalate_to_pharmacist(reason)` — đóng session, chuyển sang dược sĩ trực.

## 5. Data protection (PDPL)

- Merchant SKU + giá: dữ liệu nội bộ, không share ra ngoài.
- Audit log: user_id = mã nhân viên (không phải SĐT khách hàng). **Không** lưu thông tin định danh khách hàng trừ khi có consent.
- Nếu sau này mở rộng sang `:Patient` node: bắt buộc có quy trình consent + quyền xoá + encryption at rest.
- Khi gửi nội dung sang OpenAI: **không** bao gồm PII của khách hàng; pseudonymize trước khi gửi prompt.
- Nếu merchant yêu cầu chặt chẽ hơn: cân nhắc thay OpenAI bằng LLM on-prem (VinAI PhoGPT, Llama 3.1 fine-tune VN) hoặc Azure OpenAI với DPA.

## 6. Checklist trước khi go-live

- [ ] Dược sĩ có CCHN đã ký off goldset và disclaimer.
- [ ] Legal review Điều khoản sử dụng + Chính sách bảo mật.
- [ ] `ops.audit_log` retention + backup cấu hình.
- [ ] Rate limit + auth bật trên `/chat`.
- [ ] Thống nhất quy trình xử lý sự cố tư vấn (incident response).
- [ ] Training nhân viên: agent là công cụ **hỗ trợ**, quyết định cuối cùng do dược sĩ/nhân viên.
