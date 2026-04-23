"""FastAPI entrypoint for the agent. Skeleton — real agent arrives in Phase 5."""
from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="Pharmacy KG Agent", version="0.1.0")


class ChatRequest(BaseModel):
    user_id: str
    message: str
    session_id: str | None = None


class ChatResponse(BaseModel):
    session_id: str
    reply: str
    warnings: list[str] = []


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.post("/chat", response_model=ChatResponse)
def chat(req: ChatRequest) -> ChatResponse:
    # TODO Phase 5: wire to src.agent.graph_agent
    return ChatResponse(
        session_id=req.session_id or "pending",
        reply="Agent chưa được kết nối. Hoàn thành Phase 5.",
        warnings=["⚠️ Thông tin chỉ hỗ trợ nhân viên tra cứu, không thay thế chẩn đoán/tư vấn của bác sĩ/dược sĩ."],
    )
