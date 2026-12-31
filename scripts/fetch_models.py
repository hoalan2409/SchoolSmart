import hashlib
import pathlib
import sys
import urllib.request

ZOO = "https://media.githubusercontent.com/media/opencv/opencv_zoo/48b10fa505aeb51fbd127fc60a5c660040e823b7/models"
MODELS = {
    "detector.onnx": (
        f"{ZOO}/face_detection_yunet/face_detection_yunet_2026may.onnx",
        "ebafce4e3c118d6554634be5c27ab333b4c047a9a8c3faf1d7cf93101c22f0f0",
    ),
    "recognizer.onnx": (
        f"{ZOO}/face_recognition_sface/face_recognition_sface_2021dec.onnx",
        "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79",
    ),
    "liveness.onnx": (
        "https://github.com/yakhyo/face-anti-spoofing/releases/download/weights/MiniFASNetV2.onnx",
        "b32929adc2d9c34b9486f8c4c7bc97c1b69bc0ea9befefc380e4faae4e463907",
    ),
}
TARGET = pathlib.Path(__file__).resolve().parent.parent / "school_smart_app" / "assets" / "models"


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    TARGET.mkdir(parents=True, exist_ok=True)
    for name, (url, expected) in MODELS.items():
        path = TARGET / name
        if path.exists() and digest(path.read_bytes()) == expected:
            print(f"{name}: up to date")
            continue
        with urllib.request.urlopen(url, timeout=120) as response:
            data = response.read()
        if digest(data) != expected:
            print(f"{name}: checksum mismatch, got {digest(data)}", file=sys.stderr)
            return 1
        path.write_bytes(data)
        print(f"{name}: downloaded {len(data)} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
