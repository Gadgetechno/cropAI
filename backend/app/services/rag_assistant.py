"""Evidence-grounded RAG Agricultural Assistant using shared/knowledge_base.json.

Strictly grounded in verified extension references (ICAR, FAO, CABI, TNAU, UC IPM, Cornell).
Never invents diseases, chemical dosages, or external citations.
"""

import json
import re
from functools import lru_cache
from pathlib import Path

from app.core.config import get_settings

_TOKEN_RE = re.compile(r"[a-z0-9]+")


def _tokens(text: str) -> set[str]:
    return set(_TOKEN_RE.findall(text.lower()))


@lru_cache
def load_knowledge_base() -> dict:
    path = Path(get_settings().shared_dir) / "knowledge_base.json"
    return json.loads(path.read_text(encoding="utf-8"))


def _resolve_disease_code(
    message: str,
    predicted_class: str | None,
    abstained: bool | None,
    history: list[dict],
    kb: dict,
) -> str | None:
    msg_l = message.lower()
    diseases: dict = kb.get("diseases", {})

    # 1. Explicit disease mention in current message
    for code, entry in diseases.items():
        name = entry["disease_name"].lower()
        short = code.replace("tomato_", "").replace("_", " ")
        if short in msg_l or name in msg_l:
            return code

    # 2. Active diagnosis context (only if not abstained)
    if predicted_class and not abstained and predicted_class in diseases:
        return predicted_class

    # 3. Follow-up pronoun / implicit context from prior conversation turns
    for turn in reversed(history):
        txt = (turn.get("content") or "").lower()
        for code, entry in diseases.items():
            short = code.replace("tomato_", "").replace("_", " ")
            if short in txt or entry["disease_name"].lower() in txt:
                return code
    return None


def _detect_intent(message: str) -> str:
    t = _tokens(message)
    if t & {"treat", "treatment", "cure", "spray", "control", "manage", "management", "medicine", "fungicide", "remedy"}:
        return "treatment"
    if t & {"prevent", "prevention", "avoid", "future", "protect", "rotation", "resistant"}:
        return "prevention"
    if t & {"cause", "causes", "why", "reason", "spread", "transmit", "vector", "fungus", "bacteria", "virus"}:
        return "causes"
    if t & {"symptom", "symptoms", "sign", "signs", "look", "looks", "spot", "spots", "identify"}:
        return "symptoms"
    if t & {"recommend", "recommendation", "recommendations", "next", "action", "actions", "now", "immediately", "do"}:
        return "recommendations"
    return "full"


def _match_general_topic(message: str, kb: dict) -> dict | None:
    t = _tokens(message)
    best_topic, best_score = None, 0
    for topic in kb.get("general_topics", []):
        kw = set(topic.get("keywords", []))
        score = len(t & kw)
        if score > best_score:
            best_score = score
            best_topic = topic
    return best_topic if best_score >= 1 else None


def _format_disease_response(entry: dict, intent: str, confidence: float | None, risk_level: str | None) -> tuple[str, list[str]]:
    name = entry["disease_name"]
    lines: list[str] = []

    if confidence is not None:
        if confidence >= 0.75:
            lines.append(f"**{name}** (Model confidence: {confidence * 100:.1f}% — High).")
        elif confidence >= 0.50:
            lines.append(
                f"**Probable {name}** (Model confidence: {confidence * 100:.1f}% — Moderate). "
                "Please verify symptoms closely or consult a local agronomist before acting."
            )

    if risk_level and risk_level != "unavailable":
        lines.append(f"**Current Weather Risk**: {risk_level.capitalize()}.")

    if intent in ("full", "symptoms"):
        lines.append(f"\n**A. Disease Overview**\n{entry['overview']}")
        lines.append("**Common Symptoms:**\n" + "\n".join(f"• {s}" for s in entry["symptoms"]))

    if intent in ("full", "causes"):
        c = entry["causes"]
        lines.append(
            f"\n**B. Causes & Spread**\n"
            f"• **Causal Agent:** {c['agent']} ({c['type']})\n"
            f"• **Favourable Conditions:** {c['environmental_conditions']}\n"
            f"• **Spread:** {c['spread']}"
        )

    if intent in ("full", "treatment"):
        tr = entry["treatment"]
        lines.append("\n**C. Evidence-Based Treatment & Management**")
        lines.extend(f"• {x}" for x in tr["crop_management"])
        lines.extend(f"• {x}" for x in tr["biological_or_cultural"])
        lines.append(f"• **Precautions:** {tr['precautions']}")

    if intent in ("full", "prevention"):
        p = entry["prevention"]
        lines.append(
            f"\n**D. Prevention**\n"
            f"• **Crop Rotation:** {p['crop_rotation']}\n"
            f"• **Field Sanitation:** {p['sanitation']}\n"
            f"• **Irrigation:** {p['irrigation']}\n"
            f"• **Resistant Varieties:** {p['resistant_varieties']}"
        )

    if intent in ("full", "recommendations"):
        rec = entry["recommendations"]
        lines.append(
            f"\n**E. Recommended Next Steps**\n"
            f"• **Immediate:** {rec['immediate']}\n"
            f"• **Long-term:** {rec['long_term']}\n"
            f"• **When to Contact an Expert:** {rec['expert_trigger']}"
        )

    follow_ups = [
        f"How do I treat {name}?",
        f"How can I prevent {name} in the future?",
        f"What weather conditions cause {name}?",
    ]
    if intent == "treatment":
        follow_ups = [f"How can I prevent {name}?", "What are the symptoms to watch for?", "When should I contact an expert?"]
    elif intent == "prevention":
        follow_ups = [f"How do I manage {name} right now?", "What irrigation practices reduce disease?"]

    return "\n".join(lines).strip(), follow_ups


def answer_query(
    message: str,
    crop_code: str = "tomato",
    predicted_class: str | None = None,
    confidence: float | None = None,
    abstained: bool | None = None,
    risk_level: str | None = None,
    history: list[dict] | None = None,
) -> dict:
    kb = load_knowledge_base()
    history = history or []

    # Handle abstained / low-confidence active diagnosis when user asks about "my plant" without naming a disease
    disease_code = _resolve_disease_code(message, predicted_class, abstained, history, kb)
    general = _match_general_topic(message, kb)

    if abstained and disease_code is None and general is None:
        return {
            "reply": (
                "The scanned leaf image had **low confidence or image-quality issues**, so I cannot reliably "
                "identify a disease from it.\n\n"
                "**Recommended Next Steps:**\n"
                "• Retake a clear, well-lit photo of a single leaf filling most of the frame.\n"
                "• Avoid glare, shadows, and blur.\n"
                "• If you can describe the symptoms (e.g., yellow curling, concentric brown rings, white mold underneath), "
                "ask me directly or consult your nearest Krishi Vigyan Kendra (KVK)."
            ),
            "topic": "uncertain_diagnosis",
            "sources": [
                {"title": "National Centre for Integrated Pest Management", "org": "ICAR-NCIPM", "url": "https://ncipm.icar.gov.in/"}
            ],
            "follow_up_questions": [
                "How do I take a good leaf photo?",
                "What are common tomato diseases?",
                "How do I prevent fungal diseases during humid weather?",
            ],
            "disclaimer": kb["disclaimer"],
        }

    if disease_code and disease_code in kb["diseases"]:
        entry = kb["diseases"][disease_code]
        intent = _detect_intent(message)
        reply, follow_ups = _format_disease_response(entry, intent, confidence if disease_code == predicted_class else None, risk_level)
        return {
            "reply": reply,
            "topic": disease_code,
            "sources": entry["sources"],
            "follow_up_questions": follow_ups,
            "disclaimer": kb["disclaimer"],
        }

    if general is not None:
        reply = f"**{general['title']}**\n\n{general['summary']}\n\n" + "\n".join(
            f"• {pt}" for pt in general["points"]
        )
        return {
            "reply": reply,
            "topic": general["id"],
            "sources": general["sources"],
            "follow_up_questions": [
                "How do I prevent tomato late blight?",
                "What are the signs of yellow leaf curl virus?",
                "How does irrigation affect leaf diseases?",
            ],
            "disclaimer": kb["disclaimer"],
        }

    # Honest fallback when query is outside the verified knowledge base
    return {
        "reply": (
            f"I could not find verified extension guidance in my current knowledge base (focused on **{crop_code}** "
            "diseases and general IPM/soil/irrigation practices) for that specific question.\n\n"
            "To avoid guessing or inventing advice, I recommend:\n"
            "• Scanning a tomato leaf photo on the **Detect** screen for model-based analysis.\n"
            "• Asking about a specific condition (e.g., *early blight*, *late blight*, *bacterial spot*, *leaf mold*, "
            "*septoria*, *spider mites*, *TYLCV*, *mosaic virus*) or topic (*IPM*, *soil nutrition*, *irrigation*).\n"
            "• Contacting your local **Krishi Vigyan Kendra (KVK)** or state agricultural university for crops or issues not yet covered here."
        ),
        "topic": "out_of_scope",
        "sources": [
            {"title": "ICAR Krishi Vigyan Kendra (KVK) Portal", "org": "ICAR", "url": "https://kvk.icar.gov.in/"},
            {"title": "FAO Plant Production and Protection", "org": "FAO", "url": "https://www.fao.org/"},
        ],
        "follow_up_questions": [
            "How do I prevent tomato late blight?",
            "How does Integrated Pest Management (IPM) work?",
            "What soil pH and nutrients does tomato need?",
        ],
        "disclaimer": kb["disclaimer"],
    }
