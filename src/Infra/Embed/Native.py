from __future__ import annotations

from functools import lru_cache
import os
import threading
from typing import Any

_MODEL_NAME = "b8x/multilingual-e5-small-quantized"
_HF_REPO = "Xenova/multilingual-e5-small"
_ONNX_FILE = "onnx/model_quantized.onnx"
_EMBED_DIM = 384
_DEFAULT_BATCH_SIZE = 4

_model_lock = threading.Lock()
_model: Any = None


def _embed_batch_size() -> int:
    try:
        return max(1, int(os.environ.get("B8X_EMBED_BATCH_SIZE", str(_DEFAULT_BATCH_SIZE))))
    except ValueError:
        return _DEFAULT_BATCH_SIZE


def _get_model() -> Any:
    global _model
    if _model is not None:
        return _model
    with _model_lock:
        if _model is not None:
            return _model
        from fastembed import TextEmbedding
        from fastembed.common.model_description import ModelSource, PoolingType

        cache_dir = os.environ.get(
            "FASTEMBED_CACHE_PATH",
            os.path.expanduser("~/.cache/b8x-fastembed"),
        )
        threads = max(1, int(os.environ.get("B8X_EMBED_THREADS", "2")))
        try:
            TextEmbedding.add_custom_model(
                model=_MODEL_NAME,
                pooling=PoolingType.MEAN,
                normalization=True,
                sources=ModelSource(hf=_HF_REPO),
                dim=_EMBED_DIM,
                model_file=_ONNX_FILE,
            )
        except ValueError:
            # Already registered in this process.
            pass
        _model = TextEmbedding(
            model_name=_MODEL_NAME,
            cache_dir=cache_dir,
            threads=threads,
            providers=["CPUExecutionProvider"],
        )
        return _model


def _to_unit_list(vec: Any) -> list[float]:
    import numpy as np

    arr = np.asarray(vec, dtype=np.float32)
    norm = float(np.linalg.norm(arr))
    if norm > 0.0:
        arr = arr / norm
    return arr.tolist()


@lru_cache(maxsize=512)
def _embed_query_cached(text: str) -> tuple[float, ...]:
    model = _get_model()
    vec = next(model.embed([text]))
    return tuple(_to_unit_list(vec))


def embedOneImpl(text: str) -> list[float]:
    if not text or not text.strip():
        return []
    if text.startswith("query: "):
        return list(_embed_query_cached(text))
    model = _get_model()
    vec = next(model.embed([text]))
    return _to_unit_list(vec)


def embedBatchImpl(texts: list[str]) -> list[list[float]]:
    if not texts:
        return []
    non_empty_indices: list[int] = []
    non_empty_texts: list[str] = []
    out: list[list[float]] = [[] for _ in texts]
    for idx, t in enumerate(texts):
        if not t or not t.strip():
            continue
        if t.startswith("query: "):
            out[idx] = list(_embed_query_cached(t))
        else:
            non_empty_indices.append(idx)
            non_empty_texts.append(t)
    if not non_empty_texts:
        return out
    model = _get_model()
    # Sort by character length so short `head` passages and long `body` passages
    # are batched separately instead of padding short texts to ~512 tokens.
    order = sorted(range(len(non_empty_texts)), key=lambda i: len(non_empty_texts[i]))
    sorted_texts = [non_empty_texts[i] for i in order]
    for pos, vec in zip(
        order,
        model.embed(sorted_texts, batch_size=_embed_batch_size()),
    ):
        out[non_empty_indices[pos]] = _to_unit_list(vec)
    return out
