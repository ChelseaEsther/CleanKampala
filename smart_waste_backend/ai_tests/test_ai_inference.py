from pathlib import Path
from tempfile import TemporaryDirectory
import os

import pytest
from PIL import Image

from app.ai_inference import (
    InferenceError,
    _box_union_area,
    get_model,
    requires_manual_review,
    run_inference,
)


PROJECT_ROOT = Path(__file__).resolve().parents[2]
WEIGHTS = PROJECT_ROOT / "ai_model" / "models" / "weights.pt"
SAMPLE_PHOTO = PROJECT_ROOT / "ai_model" / "datasets" / "raw" / "large heaps" / "images (1).jpg"


def _temporary_directory() -> TemporaryDirectory:
    root = Path(os.environ.get("AI_TEST_TEMP_DIR", PROJECT_ROOT))
    return TemporaryDirectory(prefix="cleankampala-ai-test-", dir=root)


def test_box_union_area_does_not_double_count_overlaps():
    assert _box_union_area([(0, 0, 10, 10), (5, 5, 15, 15)]) == pytest.approx(175)


@pytest.mark.parametrize(
    ("confidences", "expected_review"),
    [
        ([0.93], False),
        ([0.72], False),
        ([0.38], True),
        ([0.91, 0.38, 0.72], True),
        ([0.91, 0.50, 0.72], False),
        ([], False),
    ],
)
def test_manual_review_threshold_preserves_and_checks_all_candidates(
    confidences: list[float], expected_review: bool
):
    detections = [
        {
            "class_id": 0,
            "class_name": "waste_heap",
            "confidence": confidence,
            "bbox": {"x1": 1.0, "y1": 2.0, "x2": 3.0, "y2": 4.0},
        }
        for confidence in confidences
    ]
    assert len(detections) == len(confidences)
    assert requires_manual_review(detections, 0.50) is expected_review
    assert all(detection["class_name"] == "waste_heap" for detection in detections)
    assert [detection["confidence"] for detection in detections] == confidences


def test_manual_review_threshold_rejects_invalid_configuration():
    with pytest.raises(ValueError):
        requires_manual_review([], 1.1)


def test_actual_model_loads_on_cpu_and_reports_trained_class():
    assert WEIGHTS.is_file()
    model = get_model(WEIGHTS)
    assert "waste_heap" in model.names.values()
    assert next(model.model.parameters()).device.type == "cpu"


def test_real_photo_inference_returns_valid_boxes_and_annotation():
    assert SAMPLE_PHOTO.is_file()
    with _temporary_directory() as directory:
        annotated = Path(directory) / "annotated.jpg"
        result = run_inference(SAMPLE_PHOTO, annotated, model_path=WEIGHTS)

        assert annotated.is_file()
        assert result.detection_count == len(result.detections)
        assert result.image_width > 0 and result.image_height > 0
        assert 0.0 <= result.coverage_ratio <= 1.0
        assert result.coverage_percentage == pytest.approx(result.coverage_ratio * 100)
        assert result.processing_ms >= 0
        for detection in result.detections:
            assert detection["class_name"] == "waste_heap"
            assert 0.0 <= detection["confidence"] <= 1.0
            box = detection["bbox"]
            assert 0 <= box["x1"] <= box["x2"] <= result.image_width
            assert 0 <= box["y1"] <= box["y2"] <= result.image_height


def test_confidence_one_handles_a_no_detection_photo():
    with _temporary_directory() as directory:
        tmp_path = Path(directory)
        photo = tmp_path / "blank.png"
        Image.new("RGB", (320, 240), "white").save(photo)
        annotated = tmp_path / "blank_annotated.jpg"

        result = run_inference(
            photo,
            annotated,
            model_path=WEIGHTS,
            candidate_confidence_threshold=1.0,
        )

        assert result.detections == []
        assert result.detection_count == 0
        assert result.coverage_ratio == 0.0
        assert annotated.is_file()


def test_invalid_image_is_rejected_without_annotation():
    with _temporary_directory() as directory:
        tmp_path = Path(directory)
        photo = tmp_path / "invalid.jpg"
        photo.write_bytes(b"not an image")
        annotated = tmp_path / "invalid_annotated.jpg"

        with pytest.raises(InferenceError) as error:
            run_inference(photo, annotated, model_path=WEIGHTS)

        assert error.value.error_code == "invalid_image"
        assert not annotated.exists()


def test_inference_exception_is_distinct_from_no_detections(monkeypatch):
    with _temporary_directory() as directory:
        tmp_path = Path(directory)
        photo = tmp_path / "valid.png"
        Image.new("RGB", (64, 64), "white").save(photo)
        annotated = tmp_path / "annotated.jpg"
        model = get_model(WEIGHTS)

        def fail_prediction(*args, **kwargs):
            raise RuntimeError("simulated inference engine failure")

        monkeypatch.setattr(model, "predict", fail_prediction)
        with pytest.raises(InferenceError) as error:
            run_inference(photo, annotated, model_path=WEIGHTS)
        assert error.value.error_code == "inference_failed"
        assert not annotated.exists()
