#!/usr/bin/env python3
"""Offline generator for PKScope's optional local ML form-detection model pack.

Produces:
- ``form_mobilenetv3_small.onnx`` (pretrained MobileNetV3-Small feature extractor)
- ``form_embeddings.bin`` (PKML v1 binary index with normal & shiny prototypes
  across 2D sprites, 3D HOME renders, and official artwork)
- ``ml_form_manifest.json`` (SHA-256 verified manifest compatible with `data-latest`)
- Optional ``pkscope_form_ml_pack.zip`` for immediate local in-app import testing.

The pure-Python PKML serializer, manifest builder, and ZIP packager require only
the Python standard library. Exporting the ONNX model and computing embeddings
require optional ML dependencies:

    pip install torch torchvision onnx onnxruntime pillow numpy requests
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import sqlite3
import struct
import sys
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, List, Optional, Sequence, Tuple

PKML_MAGIC = b"PKML"
PKML_VERSION = 1
DEFAULT_MODEL_FILE = "form_mobilenetv3_small.onnx"
DEFAULT_EMBEDDINGS_FILE = "form_embeddings.bin"
DEFAULT_MANIFEST_FILE = "ml_form_manifest.json"
DEFAULT_ZIP_FILE = "pkscope_form_ml_pack.zip"
DEFAULT_MEAN = (0.485, 0.456, 0.406)
DEFAULT_STD = (0.229, 0.224, 0.225)
POKEAPI_SPRITES_BASE = (
    "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon"
)

STYLE_SPRITE_2D = 0
STYLE_HOME_3D = 1
STYLE_ARTWORK = 2
STYLE_OTHER = 3


@dataclass(frozen=True)
class EmbeddingPrototype:
    pokemon_id: int
    image_id: int
    form_name: str
    is_shiny: bool
    style_tag: int
    vector: Sequence[float]


def l2_normalize(vector: Sequence[float]) -> List[float]:
    sum_sq = sum(float(v) * float(v) for v in vector)
    if sum_sq <= 1e-12:
        raise ValueError("Cannot L2-normalize a zero-norm embedding vector")
    inv = 1.0 / math.sqrt(sum_sq)
    return [float(v) * inv for v in vector]


def write_pkml_embeddings(
    prototypes: Sequence[EmbeddingPrototype],
    embedding_dim: int,
) -> bytes:
    """Serializes prototypes into PKScope's canonical PKML v1 little-endian format."""
    if embedding_dim <= 0:
        raise ValueError("embedding_dim must be positive")

    chunks: List[bytes] = [
        struct.pack(
            "<4sHHI",
            PKML_MAGIC,
            PKML_VERSION,
            embedding_dim,
            len(prototypes),
        )
    ]

    for proto in prototypes:
        if len(proto.vector) != embedding_dim:
            raise ValueError(
                f"Vector length {len(proto.vector)} does not match "
                f"embedding_dim {embedding_dim}"
            )
        norm_vec = l2_normalize(proto.vector)
        name_bytes = proto.form_name.encode("utf-8")
        if len(name_bytes) > 255:
            raise ValueError(f"Form name exceeds 255 UTF-8 bytes: {proto.form_name}")
        flags = (1 if proto.is_shiny else 0) | ((proto.style_tag & 0x07) << 1)
        chunks.append(
            struct.pack(
                "<HIBB",
                proto.pokemon_id,
                proto.image_id,
                flags,
                len(name_bytes),
            )
        )
        chunks.append(name_bytes)
        chunks.append(struct.pack(f"<{embedding_dim}f", *norm_vec))

    return b"".join(chunks)


def read_pkml_embeddings(data: bytes) -> Tuple[int, List[EmbeddingPrototype]]:
    """Parses a PKML v1 binary payload (mirrors Dart's FormEmbeddingIndex.fromBytes)."""
    if len(data) < 12:
        raise ValueError("PKML payload shorter than 12-byte header")
    magic, version, dim, count = struct.unpack_from("<4sHHI", data, 0)
    if magic != PKML_MAGIC:
        raise ValueError(f"Invalid PKML magic header: {magic!r}")
    if version != PKML_VERSION:
        raise ValueError(f"Unsupported PKML version: {version}")
    if dim == 0:
        raise ValueError("PKML embeddingDim must be greater than 0")

    offset = 12
    vec_size = dim * 4
    prototypes: List[EmbeddingPrototype] = []
    for _ in range(count):
        if offset + 8 > len(data):
            raise ValueError("Truncated PKML record header")
        pokemon_id, image_id, flags, name_len = struct.unpack_from(
            "<HIBB", data, offset
        )
        offset += 8
        if offset + name_len + vec_size > len(data):
            raise ValueError("Truncated PKML record payload")
        form_name = data[offset : offset + name_len].decode("utf-8")
        offset += name_len
        vector = list(struct.unpack_from(f"<{dim}f", data, offset))
        offset += vec_size
        prototypes.append(
            EmbeddingPrototype(
                pokemon_id=pokemon_id,
                image_id=image_id,
                form_name=form_name,
                is_shiny=(flags & 0x01) != 0,
                style_tag=(flags >> 1) & 0x07,
                vector=vector,
            )
        )

    return dim, prototypes


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest().lower()


def build_manifest(
    *,
    model_version: str,
    model_path: Path,
    embeddings_path: Path,
    embedding_dim: int,
    display_name: str = "MobileNetV3-Small",
    input_size: int = 224,
    published_at: Optional[str] = None,
    release_notes: Optional[str] = None,
    download_base_url: Optional[str] = None,
    previous_versions: Optional[Sequence[dict]] = None,
    max_versions: int = 10,
) -> dict:
    """Builds a validated ml_form_manifest.json dictionary matching Dart's schema."""
    current_entry = {
        "schemaVersion": 1,
        "modelVersion": model_version,
        "mode": "embedding",
        "displayName": display_name,
        "modelFile": model_path.name,
        "modelSha256": sha256_file(model_path),
        "modelBytes": model_path.stat().st_size,
        "embeddingsFile": embeddings_path.name,
        "embeddingsSha256": sha256_file(embeddings_path),
        "embeddingsBytes": embeddings_path.stat().st_size,
        "inputWidth": input_size,
        "inputHeight": input_size,
        "inputLayout": "nchw",
        "mean": list(DEFAULT_MEAN),
        "std": list(DEFAULT_STD),
        "embeddingDim": embedding_dim,
    }
    if published_at:
        current_entry["publishedAt"] = published_at
    if release_notes:
        current_entry["releaseNotes"] = release_notes
    if download_base_url:
        current_entry["downloadBaseUrl"] = download_base_url.rstrip("/")

    versions: List[dict] = [dict(current_entry)]
    seen_versions = {model_version}
    if previous_versions:
        for raw_entry in previous_versions:
            if not isinstance(raw_entry, dict):
                continue
            prev_ver = str(raw_entry.get("modelVersion", "")).strip()
            if not prev_ver or prev_ver in seen_versions:
                continue
            sanitized = {k: v for k, v in raw_entry.items() if k != "versions"}
            versions.append(sanitized)
            seen_versions.add(prev_ver)
            if len(versions) >= max_versions:
                break

    manifest = dict(current_entry)
    manifest["versions"] = versions
    return manifest


def create_model_zip(
    *,
    zip_path: Path,
    manifest_path: Path,
    model_path: Path,
    embeddings_path: Path,
) -> Path:
    """Bundles manifest, ONNX model, and embeddings into a local-import ZIP."""
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.write(manifest_path, arcname=DEFAULT_MANIFEST_FILE)
        zf.write(model_path, arcname=model_path.name)
        zf.write(embeddings_path, arcname=embeddings_path.name)
    return zip_path


def _export_mobilenet_v3_small_onnx(output_path: Path, input_size: int = 224) -> int:
    try:
        import torch
        import torchvision.models as models
    except ImportError as exc:  # pragma: no cover
        raise RuntimeError(
            "ONNX export requires torch and torchvision. "
            "Install via: pip install torch torchvision onnx onnxruntime pillow numpy requests"
        ) from exc

    base = models.mobilenet_v3_small(
        weights=models.MobileNet_V3_Small_Weights.DEFAULT
    )
    # Remove final classifier head to output 576-d pooled feature embeddings.
    feature_extractor = torch.nn.Sequential(
        base.features,
        base.avgpool,
        torch.nn.Flatten(1),
    )
    feature_extractor.eval()

    dummy = torch.randn(1, 3, input_size, input_size)
    with torch.no_grad():
        emb_dim = int(feature_extractor(dummy).shape[1])

    torch.onnx.export(
        feature_extractor,
        dummy,
        str(output_path),
        input_names=["input"],
        output_names=["embedding"],
        opset_version=17,
        dynamic_axes=None,
    )
    return emb_dim


def _load_multi_form_entries(db_path: Path) -> List[Tuple[int, int, str]]:
    """Returns `(pokemon_id, image_id, form_name)` for all multi-form species."""
    rows: List[Tuple[int, int, str]] = []
    with sqlite3.connect(str(db_path)) as conn:
        cursor = conn.execute("SELECT id, forms FROM pokemon")
        for pokemon_id, raw_forms in cursor.fetchall():
            if not raw_forms:
                continue
            try:
                forms = json.loads(raw_forms)
            except json.JSONDecodeError:
                continue
            non_glitch = [
                f
                for f in forms
                if isinstance(f, dict) and "glitch" not in str(f.get("name", ""))
            ]
            if len(non_glitch) < 2:
                continue
            for form in non_glitch:
                form_name = str(form.get("name", "")).strip()
                image_id = int(form.get("imageId") or pokemon_id)
                if form_name:
                    rows.append((int(pokemon_id), image_id, form_name))
    return rows


def _sprite_candidates(image_id: int) -> Iterable[Tuple[str, bool, int]]:
    yield (f"{POKEAPI_SPRITES_BASE}/{image_id}.png", False, STYLE_SPRITE_2D)
    yield (f"{POKEAPI_SPRITES_BASE}/shiny/{image_id}.png", True, STYLE_SPRITE_2D)
    yield (f"{POKEAPI_SPRITES_BASE}/other/home/{image_id}.png", False, STYLE_HOME_3D)
    yield (
        f"{POKEAPI_SPRITES_BASE}/other/home/shiny/{image_id}.png",
        True,
        STYLE_HOME_3D,
    )
    yield (
        f"{POKEAPI_SPRITES_BASE}/other/official-artwork/{image_id}.png",
        False,
        STYLE_ARTWORK,
    )
    yield (
        f"{POKEAPI_SPRITES_BASE}/other/official-artwork/shiny/{image_id}.png",
        True,
        STYLE_ARTWORK,
    )


def _generate_embeddings(
    *,
    db_path: Path,
    model_path: Path,
    sprite_cache: Path,
    input_size: int = 224,
) -> Tuple[int, List[EmbeddingPrototype]]:
    try:
        import numpy as np
        import onnxruntime as ort
        import requests
        from PIL import Image
    except ImportError as exc:  # pragma: no cover
        raise RuntimeError(
            "Embedding generation requires onnxruntime, pillow, numpy, and requests."
        ) from exc

    session = ort.InferenceSession(str(model_path))
    input_name = session.get_inputs()[0].name
    output_name = session.get_outputs()[0].name
    mean = np.array(DEFAULT_MEAN, dtype=np.float32).reshape(1, 3, 1, 1)
    std = np.array(DEFAULT_STD, dtype=np.float32).reshape(1, 3, 1, 1)

    sprite_cache.mkdir(parents=True, exist_ok=True)
    http = requests.Session()
    prototypes: List[EmbeddingPrototype] = []
    embedding_dim = 0

    for pokemon_id, image_id, form_name in _load_multi_form_entries(db_path):
        for url, is_shiny, style_tag in _sprite_candidates(image_id):
            rel_key = f"{style_tag}_{'s' if is_shiny else 'n'}_{image_id}.png"
            cache_file = sprite_cache / rel_key
            if not cache_file.exists():
                resp = http.get(url, timeout=15)
                if resp.status_code != 200:
                    continue
                cache_file.write_bytes(resp.content)
            try:
                with Image.open(cache_file) as img:
                    if img.mode in ("RGBA", "LA") or (
                        img.mode == "P" and "transparency" in img.info
                    ):
                        rgba = img.convert("RGBA")
                        bg = Image.new("RGBA", rgba.size, (240, 240, 240, 255))
                        rgb = Image.alpha_composite(bg, rgba).convert("RGB")
                    else:
                        rgb = img.convert("RGB")
                    rgb = rgb.resize(
                        (input_size, input_size),
                        Image.Resampling.BILINEAR,
                    )
                    arr = np.asarray(rgb, dtype=np.float32) / 255.0
                    arr = np.transpose(arr, (2, 0, 1))[None, ...]
                    arr = (arr - mean) / std
                vec = session.run([output_name], {input_name: arr})[0].reshape(-1)
                embedding_dim = len(vec)
                prototypes.append(
                    EmbeddingPrototype(
                        pokemon_id=pokemon_id,
                        image_id=image_id,
                        form_name=form_name,
                        is_shiny=is_shiny,
                        style_tag=style_tag,
                        vector=vec.tolist(),
                    )
                )
            except Exception as exc:
                print(
                    f"[warn] skipping {pokemon_id}/{form_name} ({url}): {exc}",
                    file=sys.stderr,
                )

    if embedding_dim == 0:
        raise RuntimeError("No sprite embeddings could be generated.")
    return embedding_dim, prototypes


def main(argv: Optional[Sequence[str]] = None) -> int:
    repo_root = Path(__file__).resolve().parent.parent.parent
    parser = argparse.ArgumentParser(
        description="Generate PKScope optional ML form-detection model pack."
    )
    parser.add_argument(
        "--db",
        type=Path,
        default=repo_root / "assets" / "db" / "pokedex.sqlite",
        help="Path to pokedex.sqlite",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=repo_root / "dist_ml",
        help="Directory for generated model pack files",
    )
    parser.add_argument(
        "--sprite-cache",
        type=Path,
        default=Path(__file__).resolve().parent / "cache" / "ml_sprites",
        help="Local cache directory for downloaded PokéAPI sprites",
    )
    parser.add_argument(
        "--model-version",
        required=True,
        help="Semantic/date version string (e.g. 2026.12.1)",
    )
    parser.add_argument(
        "--skip-export",
        action="store_true",
        help="Reuse existing form_mobilenetv3_small.onnx in --output-dir",
    )
    parser.add_argument(
        "--create-zip",
        action="store_true",
        help="Also bundle pkscope_form_ml_pack.zip for local in-app import",
    )
    parser.add_argument(
        "--previous-manifest",
        type=Path,
        default=None,
        help="Optional existing ml_form_manifest.json to carry forward version history",
    )
    parser.add_argument(
        "--published-at",
        default=None,
        help="Optional ISO date string for this model version (e.g. 2026-12-26)",
    )
    parser.add_argument(
        "--release-notes",
        default=None,
        help="Optional short description for this model version",
    )
    parser.add_argument(
        "--download-base-url",
        default=None,
        help="Optional HTTPS base URL hosting this version's assets",
    )
    args = parser.parse_args(argv)

    args.output_dir.mkdir(parents=True, exist_ok=True)
    model_path = args.output_dir / DEFAULT_MODEL_FILE
    embeddings_path = args.output_dir / DEFAULT_EMBEDDINGS_FILE
    manifest_path = args.output_dir / DEFAULT_MANIFEST_FILE

    if not args.skip_export:
        _export_mobilenet_v3_small_onnx(model_path)
    elif not model_path.exists():
        raise FileNotFoundError(f"--skip-export set but {model_path} not found")

    emb_dim, prototypes = _generate_embeddings(
        db_path=args.db,
        model_path=model_path,
        sprite_cache=args.sprite_cache,
    )
    embeddings_path.write_bytes(write_pkml_embeddings(prototypes, emb_dim))

    previous_versions: Optional[List[dict]] = None
    if args.previous_manifest and args.previous_manifest.exists():
        prev_data = json.loads(args.previous_manifest.read_text(encoding="utf-8"))
        if isinstance(prev_data, dict):
            raw_hist = prev_data.get("versions")
            if isinstance(raw_hist, list) and raw_hist:
                previous_versions = [e for e in raw_hist if isinstance(e, dict)]
            else:
                previous_versions = [prev_data]

    manifest = build_manifest(
        model_version=args.model_version,
        model_path=model_path,
        embeddings_path=embeddings_path,
        embedding_dim=emb_dim,
        published_at=args.published_at,
        release_notes=args.release_notes,
        download_base_url=args.download_base_url,
        previous_versions=previous_versions,
    )
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    if args.create_zip:
        zip_path = create_model_zip(
            zip_path=args.output_dir / DEFAULT_ZIP_FILE,
            manifest_path=manifest_path,
            model_path=model_path,
            embeddings_path=embeddings_path,
        )
        print(f"Created local import archive: {zip_path}")

    print(
        f"Generated {len(prototypes)} prototypes (dim={emb_dim}) -> {args.output_dir}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
