import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_smart_app/face/camera_frame.dart';

void main() {
  CameraDescription camera(CameraLensDirection lens, int sensor) =>
      CameraDescription(
        name: '0',
        lensDirection: lens,
        sensorOrientation: sensor,
      );

  test('frames are turned upright for every device orientation', () {
    final front = camera(CameraLensDirection.front, 270);
    final back = camera(CameraLensDirection.back, 90);
    const orientations = [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeRight,
    ];
    expect(
      [for (final o in orientations) frameRotation(front, o)],
      [270, 0, 90, 180],
    );
    expect(
      [for (final o in orientations) frameRotation(back, o)],
      [90, 0, 270, 180],
    );
  });
}
