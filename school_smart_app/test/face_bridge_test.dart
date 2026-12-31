import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_smart_app/data/database.dart';
import 'package:school_smart_app/face/face_recognizer.dart';
import 'package:school_smart_app/src/rust/frb_generated.dart';

final _library = Platform.environment['FACE_BRIDGE_LIB'];
final _samples = Platform.environment['FACE_SAMPLES'];

Future<CameraFrame> _photo(File file) async {
  final codec = await ui.instantiateImageCodec(await file.readAsBytes());
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  final bgra = Uint8List(rgba.length);
  for (var i = 0; i < rgba.length; i += 4) {
    bgra[i] = rgba[i + 2];
    bgra[i + 1] = rgba[i + 1];
    bgra[i + 2] = rgba[i];
    bgra[i + 3] = 255;
  }
  return CameraFrame(
    bytes: bgra,
    width: image.width,
    height: image.height,
    stride: image.width * 4,
    rotationDegrees: 0,
    format: FrameFormat.bgra,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FaceRecognizer recognizer;

  setUpAll(() async {
    if (_library == null) return;
    await RustLib.init(externalLibrary: ExternalLibrary.open(_library!));
    recognizer = await FaceRecognizer.load();
  });

  test('an empty NV21 frame has no face', () async {
    final result = await recognizer.recognize(
      CameraFrame(
        bytes: Uint8List(640 * 480 * 3 ~/ 2)..fillRange(0, 640 * 480, 120),
        width: 640,
        height: 480,
        stride: 640,
        rotationDegrees: 270,
        format: FrameFormat.nv21,
      ),
    );
    expect(result.feedback, FaceFeedback.noFace);
    expect(result.studentId, isNull);
  }, skip: _library == null ? 'FACE_BRIDGE_LIB is not set' : false);

  test('a malformed frame raises an error instead of crashing', () async {
    await expectLater(
      recognizer.recognize(
        CameraFrame(
          bytes: Uint8List(10),
          width: 640,
          height: 480,
          stride: 640,
          rotationDegrees: 0,
          format: FrameFormat.nv21,
        ),
      ),
      throwsA(anything),
    );
  }, skip: _library == null ? 'FACE_BRIDGE_LIB is not set' : false);

  test(
    'enrolled people are confirmed and strangers stay unknown',
    () async {
      final people =
          Directory(_samples!).listSync().whereType<Directory>().toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      final stranger = people.removeLast();
      final templates = <TemplateRow>[];
      final probes = <String, List<CameraFrame>>{};
      for (final person in [...people, stranger]) {
        final accepted = <(CameraFrame, Float32List)>[];
        for (final file in person.listSync().whereType<File>()) {
          final frame = await _photo(file);
          final capture = await recognizer.capture(frame);
          if (capture.feedback == FaceFeedback.confirmed) {
            accepted.add((frame, capture.embedding!));
          }
        }
        if (person != stranger) {
          final (_, embedding) = accepted.removeAt(0);
          templates.add(
            TemplateRow(
              id: person.path,
              studentId: person.path,
              model: recognizer.model,
              embedding: Uint8List.sublistView(embedding),
            ),
          );
        }
        probes[person.path] = [for (final (frame, _) in accepted) frame];
      }
      expect(await recognizer.useTemplates(templates), people.length);
      for (final person in people) {
        await recognizer.useTemplates(templates);
        final confirmed = <String>{};
        for (final frame in probes[person.path]!) {
          final result = await recognizer.recognize(frame);
          if (result.feedback == FaceFeedback.confirmed) {
            confirmed.add(result.studentId!);
          }
        }
        expect(confirmed, {person.path});
      }
      await recognizer.useTemplates(templates);
      expect(probes[stranger.path], isNotEmpty);
      final watch = Stopwatch()..start();
      for (final frame in probes[stranger.path]!) {
        final result = await recognizer.recognize(frame);
        expect(result.feedback, FaceFeedback.unknown);
      }
      final perFrame =
          watch.elapsedMilliseconds / probes[stranger.path]!.length;
      stdout.writeln('${perFrame.toStringAsFixed(1)} ms per frame');
    },
    skip: _library == null || _samples == null
        ? 'FACE_BRIDGE_LIB and FACE_SAMPLES are not set'
        : false,
  );
}
