import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../face/face_recognizer.dart';
import '../providers.dart';
import '../widgets/common.dart';
import '../widgets/face_camera.dart';

class EnrollFaceScreen extends ConsumerStatefulWidget {
  const EnrollFaceScreen({required this.student, super.key});

  final StudentDetails student;

  @override
  ConsumerState<EnrollFaceScreen> createState() => _EnrollFaceScreenState();
}

class _EnrollFaceScreenState extends ConsumerState<EnrollFaceScreen> {
  static const _needed = 5;
  static const _spacing = Duration(milliseconds: 700);

  late final _guardian = TextEditingController(
    text: widget.student.consentGuardian ?? widget.student.parentName,
  );
  final _captures = <List<double>>[];
  bool _consented = false;
  bool _scanning = false;
  FaceFeedback _feedback = FaceFeedback.noFace;
  DateTime _lastCapture = DateTime(0);

  @override
  void dispose() {
    _guardian.dispose();
    super.dispose();
  }

  Future<void> _onFrame(FaceRecognizer recognizer, CameraFrame frame) async {
    if (_captures.length >= _needed ||
        DateTime.now().difference(_lastCapture) < _spacing) {
      return;
    }
    final capture = await recognizer.capture(frame);
    if (!mounted) return;
    setState(() {
      _feedback = capture.feedback;
      final embedding = capture.embedding;
      if (embedding != null) {
        _captures.add(embedding.toList());
        _lastCapture = DateTime.now();
      }
    });
  }

  Future<void> _save(FaceRecognizer recognizer) async {
    try {
      await ref
          .read(apiProvider)
          .enrollFace(
            widget.student.id,
            guardian: _guardian.text,
            model: recognizer.model,
            embeddings: _captures,
          );
    } on Object {
      if (mounted) setState(_captures.clear);
      rethrow;
    }
    await ref.read(syncProvider.notifier).run();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(widget.student.fullName)),
      body: _scanning ? _scanner(context) : _consent(context),
      resizeToAvoidBottomInset: true,
      bottomNavigationBar: _scanning
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _consented && _guardian.text.trim().isNotEmpty
                    ? () => setState(() => _scanning = true)
                    : null,
                child: Text(l10n.startCapture),
              ),
            ),
    );
  }

  Widget _consent(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.consentTitle, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(l10n.consentBody),
        const SizedBox(height: 16),
        TextField(
          controller: _guardian,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: l10n.guardianName),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _consented,
          onChanged: (value) => setState(() => _consented = value ?? false),
          title: Text(l10n.consentConfirm),
        ),
      ],
    );
  }

  Widget _scanner(BuildContext context) {
    final l10n = context.l10n;
    final done = _captures.length >= _needed;
    return AsyncBody(
      value: ref.watch(faceRecognizerProvider),
      builder: (recognizer) => Column(
        children: [
          Expanded(
            child: done
                ? const Center(
                    child: Icon(
                      Icons.check_circle,
                      size: 96,
                      color: Colors.green,
                    ),
                  )
                : FaceCamera(onFrame: (frame) => _onFrame(recognizer, frame)),
          ),
          LinearProgressIndicator(value: _captures.length / _needed),
          Padding(
            padding: const EdgeInsets.all(16),
            child: done
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 12,
                    children: [
                      OutlinedButton(
                        onPressed: () => setState(_captures.clear),
                        child: Text(l10n.captureAgain),
                      ),
                      SubmitButton(
                        label: l10n.save,
                        onSubmit: () => _save(recognizer),
                      ),
                    ],
                  )
                : Text(
                    _feedback == FaceFeedback.confirmed
                        ? l10n.captureHint
                        : feedbackLabel(l10n, _feedback),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
          ),
        ],
      ),
    );
  }
}
