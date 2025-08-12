import os
import shutil
import uuid
from pathlib import Path
from typing import Tuple, List

VALID_EXTS = {".jpg", ".jpeg", ".png", ".bmp", ".webp", ".tiff"}


def ensure_folders(root: Path) -> Tuple[Path, Path, Path]:
    processing = root / "proccessing"
    error = root / "error"
    passed = root / "passed"
    for p in (processing, error, passed):
        p.mkdir(parents=True, exist_ok=True)
    return processing, error, passed


essentials = ensure_folders


def is_image_file(name: str) -> bool:
    return Path(name).suffix.lower() in VALID_EXTS


def save_uploaded_file(processing_dir: Path, file) -> Path:
    ext = Path(file.name).suffix.lower()
    if ext not in VALID_EXTS:
        ext = ".png"
    dest = processing_dir / f"upload_{uuid.uuid4().hex}{ext}"
    with open(dest, "wb") as f:
        f.write(file.getbuffer())
    return dest


def move_file(src: Path, dest_dir: Path) -> Path:
    dest = dest_dir / src.name
    shutil.move(str(src), str(dest))
    return dest


def list_images(folder: Path, limit: int = 100) -> List[Path]:
    files = [p for p in folder.iterdir() if p.is_file() and is_image_file(p.name)]
    files.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return files[:limit]


def folder_counts(processing: Path, error: Path, passed: Path) -> Tuple[int, int, int]:
    def count(p: Path) -> int:
        return sum(1 for f in p.iterdir() if f.is_file() and is_image_file(f.name))

    return count(processing), count(error), count(passed)
