import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'enroll_face_screen.dart';
import 'student_form_screen.dart';

class StudentDetailsScreen extends ConsumerWidget {
  const StudentDetailsScreen({
    required this.studentId,
    required this.classes,
    super.key,
  });

  final String studentId;
  final List<ClassRow> classes;

  Future<bool> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(ApiClient api) action,
  ) async {
    try {
      await action(ref.read(apiProvider));
      await ref.read(syncProvider.notifier).run();
      return true;
    } on ApiException catch (error) {
      if (context.mounted) {
        context.notify(describeError(context.l10n, error));
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final details = ref.watch(studentProvider(studentId));
    void reload() => ref.invalidate(studentProvider(studentId));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.studentDetails)),
      body: AsyncBody(
        value: details,
        onRetry: reload,
        builder: (student) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              student.fullName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            for (final (label, value) in _fields(context, student))
              if (value != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  subtitle: Text(value),
                ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Text(
                      student.faceCount > 0
                          ? l10n.faceEnrolled(student.consentGuardian ?? '')
                          : l10n.faceNotEnrolled,
                    ),
                    Wrap(
                      spacing: 12,
                      children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.face),
                          label: Text(
                            student.faceCount > 0
                                ? l10n.enrollAgain
                                : l10n.enrollFace,
                          ),
                          onPressed: () async {
                            await context.open<bool>(
                              EnrollFaceScreen(student: student),
                            );
                            reload();
                          },
                        ),
                        if (student.faceCount > 0)
                          OutlinedButton(
                            child: Text(l10n.eraseFace),
                            onPressed: () async {
                              if (!await confirm(
                                    context,
                                    title: l10n.eraseFace,
                                    message: l10n.eraseFaceMessage,
                                  ) ||
                                  !context.mounted) {
                                return;
                              }
                              await _run(
                                context,
                                ref,
                                (api) => api.eraseFace(studentId),
                              );
                              reload();
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit),
                    label: Text(l10n.edit),
                    onPressed: () async {
                      await context.open<void>(
                        StudentFormScreen(classes: classes, student: student),
                      );
                      reload();
                    },
                  ),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.delete),
                    label: Text(l10n.delete),
                    onPressed: () async {
                      if (!await confirm(
                            context,
                            title: l10n.deleteStudent,
                            message: l10n.areYouSureYouWantToDeleteStudent(
                              student.fullName,
                            ),
                          ) ||
                          !context.mounted) {
                        return;
                      }
                      final deleted = await _run(
                        context,
                        ref,
                        (api) => api.deleteStudent(studentId),
                      );
                      if (deleted && context.mounted) Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<(String, String?)> _fields(BuildContext context, StudentDetails s) {
    final l10n = context.l10n;
    final className = classes
        .where((c) => c.id == s.classId)
        .map((c) => c.name)
        .firstOrNull;
    return [
      (l10n.studentCode, s.code),
      (l10n.grade, className),
      (l10n.dateOfBirth, s.dateOfBirth),
      (l10n.email, s.email),
      (l10n.phone, s.phone),
      (l10n.address, s.address),
      (l10n.parentName, s.parentName),
      (l10n.parentPhone, s.parentPhone),
      (l10n.parentEmail, s.parentEmail),
    ];
  }
}
