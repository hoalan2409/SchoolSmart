import 'package:camera/camera.dart' show CameraLensDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../face/face_recognizer.dart';
import '../providers.dart';
import '../widgets/common.dart';
import '../widgets/face_camera.dart';

class FaceAttendanceScreen extends ConsumerStatefulWidget {
  const FaceAttendanceScreen({required this.classId, super.key});

  final String classId;

  @override
  ConsumerState<FaceAttendanceScreen> createState() =>
      _FaceAttendanceScreenState();
}

class _FaceAttendanceScreenState extends ConsumerState<FaceAttendanceScreen> {
  late final Future<(FaceRecognizer, int)> _ready = _prepare();
  String _status = 'present';
  CameraLensDirection _lens = CameraLensDirection.front;
  FaceFeedback _feedback = FaceFeedback.noFace;
  String? _message;
  DateTime _messageUntil = DateTime(0);

  Future<(FaceRecognizer, int)> _prepare() async {
    final recognizer = await ref.read(faceRecognizerProvider.future);
    final database = await ref.read(databaseProvider.future);
    final templates = await database.templatesOf(
      widget.classId,
      recognizer.model,
    );
    return (recognizer, await recognizer.useTemplates(templates));
  }

  Future<void> _onFrame(FaceRecognizer recognizer, CameraFrame frame) async {
    final result = await recognizer.recognize(frame);
    if (!mounted) return;
    final studentId = result.studentId;
    if (studentId != null) await _record(studentId, result.similarity);
    if (!mounted) return;
    setState(() => _feedback = result.feedback);
  }

  Future<void> _record(String studentId, double? similarity) async {
    final l10n = context.l10n;
    final database = await ref.read(databaseProvider.future);
    final today = DateTime.now();
    final student = await (database.select(
      database.students,
    )..where((s) => s.id.equals(studentId))).getSingleOrNull();
    if (student == null) return;
    final existing = await database.attendanceOf(studentId, today);
    final attended = const {'present', 'late'}.contains(existing?.status);
    if (!attended) {
      await database.mark(
        studentId: studentId,
        day: today,
        status: _status,
        method: 'face',
        similarity: similarity,
      );
      await HapticFeedback.mediumImpact();
    }
    _message = attended
        ? l10n.alreadyMarked(student.fullName)
        : l10n.markedAs(student.fullName, statusLabel(l10n, _status));
    _messageUntil = DateTime.now().add(const Duration(seconds: 3));
  }

  @override
  void deactivate() {
    final sync = ref.read(syncProvider.notifier);
    Future.microtask(sync.run);
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roster =
        ref
            .watch(
              rosterProvider((
                classId: widget.classId,
                day: dayKey(DateTime.now()),
              )),
            )
            .value ??
        const [];
    final attended = roster
        .where((e) => {'present', 'late'}.contains(e.attendance?.status))
        .length;
    final showMessage = DateTime.now().isBefore(_messageUntil);
    return Scaffold(
      appBar: AppBar(
        title: Text('${l10n.scanFaces} · $attended/${roster.length}'),
        actions: [
          IconButton(
            tooltip: l10n.switchCamera,
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => setState(
              () => _lens = _lens == CameraLensDirection.front
                  ? CameraLensDirection.back
                  : CameraLensDirection.front,
            ),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(l10n.faceEngineFailed));
          }
          final ready = snapshot.data;
          if (ready == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final (recognizer, people) = ready;
          if (people == 0) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.noEnrolledFaces, textAlign: TextAlign.center),
              ),
            );
          }
          return Column(
            children: [
              Expanded(
                child: FaceCamera(
                  lens: _lens,
                  onFrame: (frame) => _onFrame(recognizer, frame),
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                color: showMessage
                    ? Colors.green.shade700
                    : Theme.of(context).colorScheme.surfaceContainer,
                child: Text(
                  showMessage ? _message! : feedbackLabel(l10n, _feedback),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(color: showMessage ? Colors.white : null),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'present', label: Text(l10n.present)),
                    ButtonSegment(value: 'late', label: Text(l10n.late)),
                  ],
                  selected: {_status},
                  onSelectionChanged: (value) =>
                      setState(() => _status = value.single),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
