import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../src/rust/api.dart';

int frameRotation(CameraDescription camera, DeviceOrientation device) {
  final turned = switch (device) {
    DeviceOrientation.portraitUp => 0,
    DeviceOrientation.landscapeLeft => 90,
    DeviceOrientation.portraitDown => 180,
    DeviceOrientation.landscapeRight => 270,
  };
  return camera.lensDirection == CameraLensDirection.front
      ? (camera.sensorOrientation + turned) % 360
      : (camera.sensorOrientation - turned + 360) % 360;
}

CameraFrame? toCameraFrame(CameraImage image, int rotation) {
  if (image.planes.length != 1) return null;
  final plane = image.planes.single;
  final android = defaultTargetPlatform == TargetPlatform.android;
  final tightlyPacked =
      plane.bytes.length == image.width * image.height * 3 ~/ 2;
  return CameraFrame(
    bytes: plane.bytes,
    width: image.width,
    height: image.height,
    stride: android && tightlyPacked ? image.width : plane.bytesPerRow,
    rotationDegrees: android ? rotation : 0,
    format: android ? FrameFormat.nv21 : FrameFormat.bgra,
  );
}
