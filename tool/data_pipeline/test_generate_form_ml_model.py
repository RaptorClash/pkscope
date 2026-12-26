import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from generate_form_ml_model import (  # noqa: E402
    DEFAULT_EMBEDDINGS_FILE,
    DEFAULT_MANIFEST_FILE,
    DEFAULT_MODEL_FILE,
    STYLE_ARTWORK,
    STYLE_HOME_3D,
    STYLE_SPRITE_2D,
    EmbeddingPrototype,
    build_manifest,
    create_model_zip,
    read_pkml_embeddings,
    sha256_file,
    write_pkml_embeddings,
)


class GenerateFormMlModelTest(unittest.TestCase):
    def test_pkml_roundtrip_normalizes_and_preserves_flags(self) -> None:
        prototypes = [
            EmbeddingPrototype(
                pokemon_id=25,
                image_id=25,
                form_name="normal",
                is_shiny=False,
                style_tag=STYLE_SPRITE_2D,
                vector=[3.0, 4.0, 0.0],
            ),
            EmbeddingPrototype(
                pokemon_id=25,
                image_id=10094,
                form_name="original-cap",
                is_shiny=True,
                style_tag=STYLE_HOME_3D,
                vector=[0.0, 0.0, 5.0],
            ),
            EmbeddingPrototype(
                pokemon_id=666,
                image_id=666,
                form_name="meadow",
                is_shiny=False,
                style_tag=STYLE_ARTWORK,
                vector=[1.0, 0.0, 0.0],
            ),
        ]

        blob = write_pkml_embeddings(prototypes, embedding_dim=3)
        dim, decoded = read_pkml_embeddings(blob)

        self.assertEqual(dim, 3)
        self.assertEqual(len(decoded), 3)
        self.assertEqual(decoded[0].form_name, "normal")
        self.assertFalse(decoded[0].is_shiny)
        self.assertEqual(decoded[0].style_tag, STYLE_SPRITE_2D)
        self.assertAlmostEqual(decoded[0].vector[0], 0.6, places=5)
        self.assertAlmostEqual(decoded[0].vector[1], 0.8, places=5)

        self.assertEqual(decoded[1].image_id, 10094)
        self.assertTrue(decoded[1].is_shiny)
        self.assertEqual(decoded[1].style_tag, STYLE_HOME_3D)
        self.assertAlmostEqual(decoded[1].vector[2], 1.0, places=5)

    def test_rejects_invalid_magic_or_zero_norm(self) -> None:
        with self.assertRaises(ValueError):
            write_pkml_embeddings(
                [
                    EmbeddingPrototype(
                        pokemon_id=1,
                        image_id=1,
                        form_name="normal",
                        is_shiny=False,
                        style_tag=STYLE_SPRITE_2D,
                        vector=[0.0, 0.0],
                    )
                ],
                embedding_dim=2,
            )

        with self.assertRaises(ValueError):
            read_pkml_embeddings(b"XXXX\x01\x00\x02\x00\x00\x00\x00\x00")

    def test_build_manifest_and_create_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            model_path = root / DEFAULT_MODEL_FILE
            emb_path = root / DEFAULT_EMBEDDINGS_FILE
            manifest_path = root / DEFAULT_MANIFEST_FILE
            zip_path = root / "pack.zip"

            model_path.write_bytes(b"fake-onnx")
            emb_blob = write_pkml_embeddings(
                [
                    EmbeddingPrototype(
                        pokemon_id=25,
                        image_id=25,
                        form_name="normal",
                        is_shiny=False,
                        style_tag=STYLE_SPRITE_2D,
                        vector=[1.0, 0.0],
                    )
                ],
                embedding_dim=2,
            )
            emb_path.write_bytes(emb_blob)

            manifest = build_manifest(
                model_version="2026.12.1",
                model_path=model_path,
                embeddings_path=emb_path,
                embedding_dim=2,
            )
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

            self.assertEqual(manifest["schemaVersion"], 1)
            self.assertEqual(manifest["mode"], "embedding")
            self.assertEqual(manifest["modelSha256"], sha256_file(model_path))
            self.assertEqual(manifest["embeddingsSha256"], sha256_file(emb_path))

            create_model_zip(
                zip_path=zip_path,
                manifest_path=manifest_path,
                model_path=model_path,
                embeddings_path=emb_path,
            )
            with zipfile.ZipFile(zip_path, "r") as zf:
                self.assertEqual(
                    set(zf.namelist()),
                    {
                        DEFAULT_MANIFEST_FILE,
                        DEFAULT_MODEL_FILE,
                        DEFAULT_EMBEDDINGS_FILE,
                    },
                )

    def test_build_manifest_preserves_deduplicated_capped_version_history(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            model_path = root / DEFAULT_MODEL_FILE
            emb_path = root / DEFAULT_EMBEDDINGS_FILE
            model_path.write_bytes(b"fake-onnx-v2")
            emb_path.write_bytes(
                write_pkml_embeddings(
                    [
                        EmbeddingPrototype(
                            pokemon_id=25,
                            image_id=25,
                            form_name="normal",
                            is_shiny=False,
                            style_tag=STYLE_SPRITE_2D,
                            vector=[1.0, 0.0],
                        )
                    ],
                    embedding_dim=2,
                )
            )

            older = [
                {
                    "schemaVersion": 1,
                    "modelVersion": f"2026.{i:02d}.0",
                    "mode": "embedding",
                    "modelFile": DEFAULT_MODEL_FILE,
                    "modelSha256": sha256_file(model_path),
                    "modelBytes": model_path.stat().st_size,
                    "embeddingsFile": DEFAULT_EMBEDDINGS_FILE,
                    "embeddingsSha256": sha256_file(emb_path),
                    "embeddingsBytes": emb_path.stat().st_size,
                    "embeddingDim": 2,
                    "versions": [{"modelVersion": "nested-should-strip"}],
                }
                for i in range(12, 0, -1)
            ]
            # Add duplicate of new version to verify deduplication.
            older.insert(
                0,
                {
                    "schemaVersion": 1,
                    "modelVersion": "2026.12.1",
                    "mode": "embedding",
                    "modelFile": DEFAULT_MODEL_FILE,
                    "modelSha256": sha256_file(model_path),
                    "modelBytes": model_path.stat().st_size,
                    "embeddingsFile": DEFAULT_EMBEDDINGS_FILE,
                    "embeddingsSha256": sha256_file(emb_path),
                    "embeddingsBytes": emb_path.stat().st_size,
                    "embeddingDim": 2,
                },
            )

            manifest = build_manifest(
                model_version="2026.12.1",
                model_path=model_path,
                embeddings_path=emb_path,
                embedding_dim=2,
                published_at="2026-12-26",
                release_notes="Latest release",
                download_base_url="https://github.com/RaptorClash/pkscope/releases/download/data-latest",
                previous_versions=older,
            )

            self.assertEqual(manifest["publishedAt"], "2026-12-26")
            self.assertEqual(manifest["releaseNotes"], "Latest release")
            versions = manifest["versions"]
            self.assertEqual(len(versions), 10)
            self.assertEqual(versions[0]["modelVersion"], "2026.12.1")
            self.assertEqual(versions[1]["modelVersion"], "2026.12.0")
            self.assertEqual(
                len({v["modelVersion"] for v in versions}),
                len(versions),
            )
            for entry in versions:
                self.assertNotIn("versions", entry)


if __name__ == "__main__":
    unittest.main()
