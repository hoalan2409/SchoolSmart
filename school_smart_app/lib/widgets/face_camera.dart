import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../face/camera_frame.dart';
import '../face/face_recognizer.dart';
import '../l10n/app_localizations.dart';
import 'common.dart';

class FaceCamera extends StatefulWidget {
  const FaceCamera({
    required this.onFrame,
    this.lens = CameraLensDirection.front,
    super.key,
  });

  final Future<void> Function(CameraFrame frame) onFrame;
  final CameraLensDirection lens;

  @override
  State<FaceCamera> createState() => _FaceCameraState();
}

class _FaceCameraState extends State<FaceCamera> {
  CameraController? _controller;
  late final AppLifecycleListener _lifecycle;
  Future<void> _transition = Future.value();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => _enqueue(_stop),
      onResume: () => _enqueue(_start),
    );
    _enqueue(_start);
  }

  @override
  void didUpdateWidget(FaceCamera oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lens != widget.lens) {
      _enqueue(() async {
        await _stop();
        await _start();
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _enqueue(_stop);
    super.dispose();
  }

  void _enqueue(Future<void> Function() step) {
    _transition = _transition.then((_) => step()).catchError((Object error) {
      if (mounted) {
        setState(
          () => _error = error is CameraException ? error.code : 'camera',
        );
      }
    });
  }

  Future<void> _start() async {
    if (_controller != null || !mounted) return;
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw CameraException('NoCamera', '');
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == widget.lens,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: defaultTargetPlatform == TargetPlatform.android
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    try {
      await controller.initialize();
      await controller.startImageStream(
        (image) => _process(
          image,
          frameRotation(camera, controller.value.deviceOrientation),
        ),
      );
    } on Object {
      await controller.dispose();
      rethrow;
    }
    _controller = controller;
    if (mounted) setState(() => _error = null);
  }

  Future<void> _stop() async {
    final controller = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await controller?.dispose();
  }

  Future<void> _process(CameraImage image, int rotation) async {
    if (_busy || !mounted) return;
    final frame = toCameraFrame(image, rotation);
    if (frame == null) return;
    _busy = true;
    try {
      await widget.onFrame(frame);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!.contains('AccessDenied') || _error!.contains('Permission')
                ? context.l10n.cameraDenied
                : context.l10n.cameraUnavailable,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(child: CameraPreview(controller));
  }
}

String feedbackLabel(AppLocalizations l10n, FaceFeedback feedback) =>
    switch (feedback) {
      FaceFeedback.noFace => l10n.faceNone,
      FaceFeedback.multipleFaces => l10n.faceMultiple,
      FaceFeedback.moveCloser => l10n.faceCloser,
      FaceFeedback.lookStraight => l10n.faceStraight,
      FaceFeedback.tooDark => l10n.faceDark,
      FaceFeedback.tooBright => l10n.faceBright,
      FaceFeedback.holdStill => l10n.faceStill,
      FaceFeedback.notLive => l10n.faceNotLive,
      FaceFeedback.unknown => l10n.faceUnknown,
      FaceFeedback.verifying => l10n.faceVerifying,
      FaceFeedback.confirmed => l10n.faceConfirmed,
    };
