from fastapi import APIRouter

from app.api.deps import CurrentUser
from app.schemas import AssistantChatIn, AssistantChatOut
from app.services.rag_assistant import answer_query

router = APIRouter(prefix="/assistant", tags=["assistant"])


@router.post("/chat", response_model=AssistantChatOut)
def chat(body: AssistantChatIn, _: CurrentUser) -> AssistantChatOut:
    result = answer_query(
        message=body.message,
        crop_code=body.crop_code,
        predicted_class=body.predicted_class,
        confidence=body.confidence,
        abstained=body.abstained,
        risk_level=body.risk_level,
        history=[h.model_dump() for h in body.history],
    )
    return AssistantChatOut(**result)
