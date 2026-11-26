"""CPU inference helpers for the trained CleanKampala waste detector."""

from __future__ import annotations

import logging
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import cv2
from PIL import Image, UnidentifiedImageError
from ultralytics import YOLO

logger = logging.getLogger(__name__)
MAX_IMAGE_PIXELS = 40_000_000
DEFAULT_MODEL_PATH = Path(__file__).resolve().parents[2] / "ai_model" / "models" / "weights.pt"


class InferenceError(RuntimeError):
    """An inference failure with a safe, stable code for persistence."""

    def __init__(self, error_code: str, message: str) -> None:
        super().__init__(message)
        self.error_code = error_code


@dataclass(frozen=True)
class InferenceResult:
    detections: list[dict[str, Any]]
    detection_count: int
    coverage_ratio: float
    coverage_percentage: float
    processing_ms: int
    image_width: int
    image_height: int


_model: YOLO | None = None
_model_path: Path | None = None
_model_lock = threading.Lock()
_inference_lock = threading.Lock()


def get_model(model_path: Path | str = DEFAULT_MODEL_PATH) -> YOLO:
    """Load the trained model once per backend process and reuse it."""
    global _model, _model_path
    resolved = Path(model_path).expanduser().resolve()
    if _model is not None and _model_path == resolved:
        return _model
    with _model_lock:
        if _model is not None and _model_path == resolved:
            return _model
        if not resolved.is_file():
            raise InferenceError("model_unavailable", "Configured detection model is missing.")
        try:
            loaded = YOLO(str(resolved))
        except Exception as exc:
            logger.exception("Could not initialize the configured waste detection model.")
            raise InferenceError("model_unavailable", "Could not initialize the detection model.") from exc
        _model = loaded
        _model_path = resolved
        return loaded


def _validate_image(image_path: Path) -> tuple[int, int]:
    try:
        with Image.open(image_path) as image:
            width, height = image.size
            if width <= 0 or height <= 0 or width * height > MAX_IMAGE_PIXELS:
                raise InferenceError("invalid_image", "Image dimensions are not supported.")
            image.verify()
        with Image.open(image_path) as image:
            image.load()
            return width, height
    except InferenceError:
        raise
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise InferenceError("invalid_image", "Image file is invalid or unreadable.") from exc


def _box_union_area(boxes: list[tuple[float, float, float, float]]) -> float:
    """Compute the 2D union of boxes so overlaps do not inflate coverage."""
    if not boxes:
        return 0.0
    x_edges = sorted({edge for box in boxes for edge in (box[0], box[2])})
    area = 0.0
    for left, right in zip(x_edges, x_edges[1:]):
        if right <= left:
            continue
        intervals = sorted(
            (top, bottom)
            for x1, top, x2, bottom in boxes
            if x1 < right and x2 > left and bottom > top
        )
        covered_y = 0.0
        if intervals:
            start, end = intervals[0]
            for next_start, next_end in intervals[1:]:
                if next_start > end:
                    covered_y += end - start
                    start, end = next_start, next_end
                else:
                    end = max(end, next_end)
            covered_y += end - start
        area += (right - left) * covered_y
    return area


def requires_manual_review(
    detections: list[dict[str, Any]], review_threshold: float
) -> bool:
    """Return whether any retained detection falls below the review threshold."""
    if not 0.0 <= review_threshold <= 1.0:
        raise ValueError("review_threshold must be between 0 and 1")
    return any(float(detection["confidence"]) < review_threshold for detection in detections)


def run_inference(
    image_path: Path | str,
    annotated_path: Path | str,
    *,
    model_path: Path | str = DEFAULT_MODEL_PATH,
    candidate_confidence_threshold: float = 0.01,
    image_size: int = 640,
) -> InferenceResult:
    """Detect waste heaps on CPU and save a separate annotated JPEG."""
    source = Path(image_path).resolve()
    output = Path(annotated_path).resolve()
    if not 0.0 <= candidate_confidence_threshold <= 1.0:
        raise ValueError("candidate_confidence_threshold must be between 0 and 1")
    width, height = _validate_image(source)
    model = get_model(model_path)

    started = time.perf_counter()
    try:
        # Ultralytics model state is shared by requests, so serialize inference.
        with _inference_lock:
            results = model.predict(
                source=str(source),
                device="cpu",
                # This is only the minimum retained candidate score. Manual
                # review is decided separately after all model boxes are kept.
                conf=candidate_confidence_threshold,
                imgsz=image_size,
                verbose=False,
            )
            if not results:
                raise InferenceError("inference_failed", "The detector returned no result.")
            result = results[0]
            detections: list[dict[str, Any]] = []
            union_boxes: list[tuple[float, float, float, float]] = []
            boxes = result.boxes
            if boxes is not None:
                xyxy = boxes.xyxy.cpu().tolist()
                class_ids = boxes.cls.cpu().tolist()
                confidences = boxes.conf.cpu().tolist()
                names = result.names
                for coordinates, class_id_value, confidence_value in zip(
                    xyxy, class_ids, confidences
                ):
                    x1, y1, x2, y2 = coordinates
                    x1 = min(max(float(x1), 0.0), float(width))
                    x2 = min(max(float(x2), 0.0), float(width))
                    y1 = min(max(float(y1), 0.0), float(height))
                    y2 = min(max(float(y2), 0.0), float(height))
                    class_id = int(class_id_value)
                    class_name = names.get(class_id, str(class_id)) if isinstance(names, dict) else names[class_id]
                    detection = {
                        "class_id": class_id,
                        "class_name": str(class_name),
                        "confidence": float(confidence_value),
                        "bbox": {"x1": x1, "y1": y1, "x2": x2, "y2": y2},
                    }
                    detections.append(detection)
                    union_boxes.append((x1, y1, x2, y2))
            plotted = result.plot(labels=True, conf=True, line_width=3)
            success, encoded = cv2.imencode(".jpg", plotted)
            if not success:
                raise InferenceError("annotation_failed", "Could not encode the annotated image.")
            output.parent.mkdir(parents=True, exist_ok=True)
            temporary = output.with_name(output.name + ".part")
            try:
                temporary.write_bytes(encoded.tobytes())
                temporary.replace(output)
            finally:
                temporary.unlink(missing_ok=True)
    except InferenceError:
        raise
    except Exception as exc:
        logger.exception("Waste detection inference failed.")
        raise InferenceError("inference_failed", "Waste detection could not be completed.") from exc

    ratio = min(1.0, _box_union_area(union_boxes) / float(width * height))
    return InferenceResult(
        detections=detections,
        detection_count=len(detections),
        coverage_ratio=ratio,
        coverage_percentage=ratio * 100.0,
        processing_ms=max(0, round((time.perf_counter() - started) * 1000)),
        image_width=width,
        image_height=height,
    )
