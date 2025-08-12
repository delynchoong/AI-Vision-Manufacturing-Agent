# Real-time Defect Detection (Azure OpenAI Vision)

A lightweight Streamlit app that performs real-time defect detection on batch images using Azure OpenAI (GPT‑4o family). Images are uploaded, placed into the `proccessing` folder, inspected one-by-one, and then moved to either `error` (defects found) or `passed` (no defects). The UI shows live inspection status, previews, and folder counts.

## Features

- Batch upload images via web UI (drag & drop)
- Live inspection feed with per-image status
- Uses Azure OpenAI vision (GPT‑4o family) to detect defects (configurable deployment)
- Images automatically routed to `error` (red) or `passed`
- Folder counters + quick gallery previews
- Safe fallback (no API key): runs in mock mode for demos

## Project structure

- `app.py` – Streamlit UI and orchestration
- `src/vision.py` – Azure OpenAI Vision client and analyzer
- `src/file_ops.py` – Folder setup, saving/moving images, counters
- `requirements.txt` – Python dependencies
- Folders created on first run:
  - `proccessing/`
  - `error/`
  - `passed/`

## Prerequisites

- Python 3.9+
- Azure OpenAI resource with a Chat Completions deployment (e.g., gpt-4o or gpt-4o-mini) that supports images.
  - Required env vars:
    - `AZURE_OPENAI_ENDPOINT` (e.g., <https://my-aoai.openai.azure.com>)
    - `AZURE_OPENAI_API_KEY`
    - `AZURE_OPENAI_DEPLOYMENT` (your deployment name, not the base model name)
    - `AZURE_OPENAI_API_VERSION` (default: 2024-08-01-preview)

Create a `.env` file in the project root:

```env
AZURE_OPENAI_ENDPOINT=https://your-resource-name.openai.azure.com
AZURE_OPENAI_API_KEY=your_azure_openai_key
AZURE_OPENAI_DEPLOYMENT=gpt-4o-mini
AZURE_OPENAI_API_VERSION=2024-08-01-preview
CONFIDENCE_THRESHOLD=0.5
MOCK_MODE=0
```

## Install and run

1) Create and activate a virtual environment (optional but recommended)

```pwsh
python -m venv .venv
.\.venv\Scripts\Activate.ps1
```

1) Install dependencies

```pwsh
pip install -r requirements.txt
```

1) Run the app

```pwsh
streamlit run app.py
```

Then open the local URL shown (usually <http://localhost:8501>). Drag and drop images to upload and start inspection.

## Configuration

- `AZURE_OPENAI_DEPLOYMENT` env var selects your Azure OpenAI deployment (default: `gpt-4o-mini`).
- `CONFIDENCE_THRESHOLD` env var (0–1) gates decisions (default: 0.5).
- `MOCK_MODE` env var ("1" or "0"): when set to 1, simulates results to demo UI without calling the API (used if API key missing).

## Notes

- GPT models are probabilistic; validate on your own data.
- This sample does not draw bounding boxes; it flags images with a red frame when a defect is detected and stores a short reason.

## Troubleshooting

- If you see errors initializing the client, ensure `AZURE_OPENAI_ENDPOINT`, `AZURE_OPENAI_API_KEY`, and `AZURE_OPENAI_DEPLOYMENT` are set. Use mock mode for demos without credentials.
- If uploads hang, check that the `proccessing`, `error`, and `passed` folders are writable.
- Large batches may take time; use `gpt-4o-mini` to reduce latency and cost.

## License

MIT
