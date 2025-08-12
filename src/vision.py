import base64
import os
import random
from dataclasses import dataclass
from io import BytesIO
from pathlib import Path
from typing import Optional

from PIL import Image, ImageOps
from dotenv import load_dotenv

# Azure OpenAI via OpenAI SDK v1
from openai import AzureOpenAI

load_dotenv()

# Azure OpenAI configuration (use your deployment name for model)
AZURE_OPENAI_ENDPOINT = os.getenv("AZURE_OPENAI_ENDPOINT")
AZURE_OPENAI_API_KEY = os.getenv("AZURE_OPENAI_API_KEY")
AZURE_OPENAI_API_VERSION = os.getenv("AZURE_OPENAI_API_VERSION", "2024-08-01-preview")
AZURE_OPENAI_DEPLOYMENT = os.getenv("AZURE_OPENAI_DEPLOYMENT", "gpt-4o-mini")

CONFIDENCE_THRESHOLD = float(os.getenv("CONFIDENCE_THRESHOLD", "0.5"))
MOCK_MODE = os.getenv("MOCK_MODE", "0") == "1" or not (AZURE_OPENAI_ENDPOINT and AZURE_OPENAI_API_KEY and AZURE_OPENAI_DEPLOYMENT)

PROMPT_TEMPLATE = (
    "You are a quality control assistant. Given a product image, identify whether there is any visible damage or manufacturing defect. "
    "If a defect exists, briefly describe it. Provide a JSON object with fields: 'defect' (true/false), 'confidence' (0-1), 'reason' (<=20 words)."
)


@dataclass
class AnalysisResult:
    defect: bool
    confidence: float
    reason: str
    annotated_image: Optional[Image.Image] = None


def _encode_image_to_base64(img: Image.Image) -> str:
    with BytesIO() as buf:
        img.save(buf, format="PNG")
        return base64.b64encode(buf.getvalue()).decode("utf-8")


def _add_border(img: Image.Image, color: str) -> Image.Image:
    return ImageOps.expand(img, border=6, fill=color)


def analyze_image(image_path: Path) -> AnalysisResult:
    img = Image.open(image_path).convert("RGB")

    if MOCK_MODE:
        # Simple mock: random decision, defect more likely if filename contains keywords
        name = image_path.name.lower()
        bias = 0.7 if any(k in name for k in ["crack", "dent", "scratch", "broken", "defect"]) else 0.3
        defect = random.random() < bias
        confidence = round(random.uniform(0.55, 0.95), 2)
        reason = "Mock: visible anomaly" if defect else "Mock: no visible issues"
        annotated = _add_border(img, "red" if defect else "green")
        return AnalysisResult(defect=defect, confidence=confidence, reason=reason, annotated_image=annotated)

    client = AzureOpenAI(
        api_key=AZURE_OPENAI_API_KEY,
        api_version=AZURE_OPENAI_API_VERSION,
        azure_endpoint=AZURE_OPENAI_ENDPOINT,
    )

    b64 = _encode_image_to_base64(img)

    messages = [
        {
            "role": "user",
            "content": [
                {"type": "text", "text": PROMPT_TEMPLATE},
                {
                    "type": "image_url",
                    "image_url": {"url": f"data:image/png;base64,{b64}"},
                },
            ],
        }
    ]

    try:
        resp = client.chat.completions.create(
            model=AZURE_OPENAI_DEPLOYMENT,  # deployment name, not model ID
            messages=messages,
            temperature=0.2,
            response_format={"type": "json_object"},
            max_tokens=150,
        )
        content = resp.choices[0].message.content.strip()
    except Exception as e:
        annotated = _add_border(img, "green")
        return AnalysisResult(
            defect=False,
            confidence=0.0,
            reason=f"Azure OpenAI error: {str(e)[:180]}",
            annotated_image=annotated,
        )

    # Minimal parsing with safety
    import json

    try:
        data = json.loads(content)
        defect = bool(data.get("defect"))
        confidence = float(data.get("confidence", 0.5))
        reason = str(data.get("reason", ""))[:120]
    except Exception:
        defect = False
        confidence = 0.0
        reason = "Parsing error or unexpected model output"

    decision_defect = defect and confidence >= CONFIDENCE_THRESHOLD
    annotated = _add_border(img, "red" if decision_defect else "green")

    return AnalysisResult(
        defect=decision_defect,
        confidence=confidence,
        reason=reason,
        annotated_image=annotated,
    )
