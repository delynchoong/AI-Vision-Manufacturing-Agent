# Real-time Defect Detection (Azure OpenAI Vision)

A lightweight Streamlit app that performs real-time defect detection on batch images using Azure OpenAI (GPT‑4o family). Images are uploaded, placed into the `proccessing` folder, inspected one-by-one, and then moved to either `error` (defects found) or `passed` (no defects). The UI shows live inspection status, previews, and folder counts.

```mermaid
flowchart LR
  A[Upload Image] --> B[proccessing]
  B --> C{Azure OpenAI GPT-5 Vision}
  C -->|Pass| D[passed]
  C -->|Fail| E[error]
```
  
## Features

- Batch upload images via web UI (drag & drop)
- Live inspection feed with per-image status
- Uses Azure OpenAI vision (GPT‑4o family) to detect defects (configurable deployment)
- Images automatically routed to `error` (red) or `passed`
- Folder counters + quick gallery previews
- Safe fallback (no API key): runs in mock mode for demos
![alt text](image.png)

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

Recommended setup using a virtual environment and pip.

1) Create and activate a virtual environment

```pwsh
python -m venv .venv 
.\.venv\Scripts\Activate.ps1
```

1) Install dependencies

```pwsh
pip install -r requirements.txt
```

1) Run the Streamlit app

```pwsh
# If Streamlit is not on PATH, use the venv Python:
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

---

## Deploying to Azure (App Service + Azure OpenAI + Storage)

This repo includes an `infra/main.bicep` template that provisions:

- Azure OpenAI (Cognitive Services) account (kind: OpenAI)
- Azure Storage Account (with a private Blob container `images`)
- Linux App Service Plan and a Web App configured for Python and Streamlit

### Prereqs

- Azure CLI logged in and the target subscription selected
- A resource group exists, e.g. `rg-vision-dev` in `eastus` (ensure OpenAI is available in your region)

### Deploy

```pwsh
# Deploy using Azure Developer CLI (azd)

# 1. Initialize the project (if not already done)
azd init

# 2. Provision Azure resources using the Bicep template
azd provision

# 3. (Optional) Deploy your application code
azd deploy
```

This will use the `infra/main.bicep` template to provision all required Azure resources. Follow the prompts to select your subscription and resource group, or use `azd env set` to preconfigure environment variables. After provisioning, outputs will include the App Service host name and Azure OpenAI endpoint.

Outputs include the App Service default host name and the Azure OpenAI endpoint. After provisioning, publish your app code to the Web App, and set app settings if needed. App settings set by the template:

- `AZURE_OPENAI_ENDPOINT` (from the provisioned account)
- `AZURE_OPENAI_API_VERSION` (default `2024-08-01-preview`)
- `AZURE_OPENAI_DEPLOYMENT` (parameter you provided)
- `WEBSITES_PORT=8501`

### Publish code to App Service (one-time zip deploy example)

```pwsh
$appName = "${prefix}-app"
Compress-Archive -Path * -DestinationPath app.zip -Force
az webapp deployment source config-zip -g $rg -n $appName --src app.zip
```

### Configure Azure OpenAI key

This sample uses key-based auth by default. In production prefer Managed Identity + Azure OpenAI data-plane RBAC when available.

Set the API key on your Web App (replace with your key):

```pwsh
az webapp config appsettings set -g $rg -n $appName --settings AZURE_OPENAI_API_KEY="<your-key>"
```

Alternatively, for local dev use a `.env` file (not checked in) as shown earlier.

## Storage options for image input/output

You can store images locally (default) or in Azure Blob Storage.

1) Local filesystem (default)

- App writes to `proccessing/`, `error/`, and `passed` folders under the app root.
- No Azure configuration required.

1) Azure Blob Storage (alternative)

- Use the provisioned Storage Account and `images` container.
- Recommended approaches:
  - Mount via Web App storage mounting (SMB/Blob) and point your app paths to the mount directory.
  - Or update `src/file_ops.py` to use the Azure Storage Blob SDK (e.g., `azure-storage-blob`) to upload/list/move images in the container.
- Environment variables you might add:
  - `AZURE_STORAGE_ACCOUNT` – storage account name
  - `AZURE_STORAGE_BLOB_CONTAINER=images`
  - `AZURE_STORAGE_CONNECTION_STRING` or use Managed Identity with RBAC (Blob Data Contributor)

To install the SDK locally:

```pwsh
pip install azure-storage-blob
```

Minimal sample for Blob client using connection string:

```python
from azure.storage.blob import BlobServiceClient
import os

conn = os.getenv("AZURE_STORAGE_CONNECTION_STRING")
bsc = BlobServiceClient.from_connection_string(conn)
container = bsc.get_container_client(os.getenv("AZURE_STORAGE_BLOB_CONTAINER", "images"))

# upload
with open("./proccessing/example.png", "rb") as f:
    container.upload_blob(name="example.png", data=f, overwrite=True)
```

For production, prefer Managed Identity on the Web App and assign Blob Data Contributor on the storage account, then build the client with `DefaultAzureCredential` and a Blob URL.
