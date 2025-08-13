import os
from pathlib import Path
from typing import List

import streamlit as st
from PIL import Image

from src.file_ops import ensure_folders, save_uploaded_file, move_file, list_images, folder_counts
from src.vision import analyze_image
import os

ROOT = Path(__file__).parent
PROCESSING_DIR, ERROR_DIR, PASSED_DIR = ensure_folders(ROOT)

st.set_page_config(page_title="AI Defect Detection", layout="wide")

st.title("AI Vision – Real-time Defect Detection")

with st.sidebar:
    st.header("Folders")
    p_count, e_count, g_count = folder_counts(PROCESSING_DIR, ERROR_DIR, PASSED_DIR)
    st.metric("proccessing", p_count)
    st.metric("error", e_count)
    st.metric("passed", g_count)

    st.divider()
    st.subheader("Settings")
    st.caption("Azure settings come from environment variables. See README.")
    with st.expander("Azure OpenAI config (masked)"):
        ep = os.getenv("AZURE_OPENAI_ENDPOINT", "")
        dep = os.getenv("AZURE_OPENAI_DEPLOYMENT", "")
        ver = os.getenv("AZURE_OPENAI_API_VERSION", "")
        st.write({
            "endpoint": (ep[:40] + "…") if ep else "",
            "deployment": dep,
            "api_version": ver,
            "has_api_key": bool(os.getenv("AZURE_OPENAI_API_KEY")),
        })
        st.caption("Tip: 404 often means the deployment name doesn't exist in this endpoint or the API version is unsupported.")

# Upload Section
st.subheader("1) Upload batch images")
uploaded = st.file_uploader(
    "Drop images here or browse",
    type=["jpg", "jpeg", "png", "bmp", "webp", "tiff"],
    accept_multiple_files=True,
)

cols = st.columns(2)

with cols[0]:
    if st.button("Save to proccessing folder", type="primary") and uploaded:
        saved_paths: List[Path] = []
        for uf in uploaded:
            saved = save_uploaded_file(PROCESSING_DIR, uf)
            saved_paths.append(saved)
        st.success(f"Saved {len(saved_paths)} image(s) to proccessing.")

with cols[1]:
    if st.button("Clear proccessing folder"):
        for p in list(PROCESSING_DIR.glob("*")):
            if p.is_file():
                try:
                    p.unlink()
                except Exception:
                    pass
        st.info("Cleared proccessing.")

st.divider()

# Inspection Section
st.subheader("2) Inspect images in proccessing")

proc_images = list_images(PROCESSING_DIR, limit=200)

if not proc_images:
    st.info("No images in proccessing. Upload and save to start.")
else:
    grid_cols = st.columns(3)
    results = []
    for idx, img_path in enumerate(proc_images):
        col = grid_cols[idx % 3]
        with col:
            with st.container(border=True):
                st.caption(img_path.name)
                result = analyze_image(img_path)
                results.append((img_path, result))
                if result.annotated_image:
                    st.image(result.annotated_image, use_container_width=True)
                else:
                    st.image(Image.open(img_path), use_container_width=True)
                st.write(
                    f"Defect: {'Yes' if result.defect else 'No'}  |  Confidence: {result.confidence:.2f}  |  {result.reason}"
                )

    # After showing, move files accordingly
    moved_err = 0
    moved_pass = 0
    for img_path, result in results:
        if result.defect:
            move_file(img_path, ERROR_DIR)
            moved_err += 1
        else:
            move_file(img_path, PASSED_DIR)
            moved_pass += 1

    st.success(f"Moved {moved_err} to error, {moved_pass} to passed.")

st.divider()

# Galleries
c1, c2 = st.columns(2)
with c1:
    st.subheader("Passed gallery (latest)")
    for p in list_images(PASSED_DIR, limit=12):
        st.image(str(p), caption=p.name, use_container_width=True)

with c2:
    st.subheader("Error gallery (latest)")
    for p in list_images(ERROR_DIR, limit=12):
        st.image(str(p), caption=p.name, use_container_width=True)
