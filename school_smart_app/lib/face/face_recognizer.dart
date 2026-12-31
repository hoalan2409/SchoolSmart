import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../data/database.dart';
import '../src/rust/api.dart';
import '../src/rust/frb_generated.dart';

export '../src/rust/api.dart'
    show Capture, CameraFrame, FaceFeedback, FrameFormat, Recognition;

class FaceRecognizer {
  FaceRecognizer._(this._session);

  final FaceSession _session;

  static Future<FaceRecognizer> load() async {
    if (!RustLib.instance.initialized) await RustLib.init();
    final [detector, recognizer, liveness] = await Future.wait([
      _model('detector'),
      _model('recognizer'),
      _model('liveness'),
    ]);
    return FaceRecognizer._(
      await FaceSession.load(
        detector: detector,
        recognizer: recognizer,
        liveness: liveness,
      ),
    );
  }

  static Future<Uint8List> _model(String name) async {
    final data = await rootBundle.load('assets/models/$name.onnx');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  String get model => modelId();

  Future<int> useTemplates(List<TemplateRow> templates) => _session.setGallery(
    templates: [
      for (final t in templates)
        FaceTemplate(
          studentId: t.studentId,
          embedding: Float32List.fromList(
            ApiClient.decodeEmbedding(t.embedding),
          ),
        ),
    ],
  );

  Future<Recognition> recognize(CameraFrame frame) =>
      _session.recognize(frame: frame);

  Future<Capture> capture(CameraFrame frame) => _session.capture(frame: frame);
}
