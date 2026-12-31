import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../providers.dart';
import '../widgets/class_picker.dart';
import '../widgets/common.dart';
import 'face_attendance_screen.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  String? _classId;
  DateTime _day = DateTime.now();

  Future<void> _mark(Iterable<RosterEntry> entries, String status) async {
    final database = await ref.read(databaseProvider.future);
    await database.transaction(() async {
      for (final entry in entries) {
        await database.mark(
          studentId: entry.student.id,
          day: _day,
          status: status,
          method: 'manual',
        );
      }
    });
    await ref.read(syncProvider.notifier).run();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: now.subtract(const Duration(days: 44)),
      lastDate: now,
    );
    if (day != null) setState(() => _day = day);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isToday = dayKey(_day) == dayKey(DateTime.now());
    return AsyncBody(
      value: ref.watch(classesProvider),
      builder: (classes) {
        if (classes.isEmpty) return Center(child: Text(l10n.noClasses));
        final classId = classes.any((c) => c.id == _classId)
            ? _classId!
            : classes.first.id;
        final roster = ref.watch(
          rosterProvider((classId: classId, day: dayKey(_day))),
        );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: ClassPicker(
                      classes: classes,
                      selected: classId,
                      onChanged: (id) => setState(() => _classId = id),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.calendar_today),
                    label: Text('${_day.day}/${_day.month}'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AsyncBody(
                value: roster,
                builder: (entries) {
                  if (entries.isEmpty) {
                    return Center(child: Text(l10n.noStudentsFound));
                  }
                  final unmarked = entries.where((e) => e.attendance == null);
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          spacing: 12,
                          children: [
                            if (isToday)
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => context.open<void>(
                                    FaceAttendanceScreen(classId: classId),
                                  ),
                                  icon: const Icon(Icons.face),
                                  label: Text(l10n.scanFaces),
                                ),
                              ),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: unmarked.isEmpty
                                    ? null
                                    : () => _mark(unmarked.toList(), 'absent'),
                                child: Text(l10n.markRestAbsent),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (_, index) => _RosterTile(
                            entry: entries[index],
                            onMark: (status) => _mark([entries[index]], status),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RosterTile extends StatelessWidget {
  const _RosterTile({required this.entry, required this.onMark});

  final RosterEntry entry;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final attendance = entry.attendance;
    return ListTile(
      leading: Icon(
        attendance?.method == 'face' ? Icons.face : Icons.person,
        color: statusColor(attendance?.status),
      ),
      title: Text(entry.student.fullName),
      subtitle: Text(
        attendance?.rejected ?? false
            ? '${entry.student.code} · ${l10n.rejectedByServer}'
            : entry.student.code,
      ),
      trailing: PopupMenuButton<String>(
        onSelected: onMark,
        itemBuilder: (_) => [
          for (final status in ['present', 'late', 'absent', 'excused'])
            PopupMenuItem(
              value: status,
              child: Text(statusLabel(l10n, status)),
            ),
        ],
        child: Chip(
          label: Text(
            attendance == null
                ? l10n.notMarked
                : statusLabel(l10n, attendance.status),
          ),
          side: BorderSide(color: statusColor(attendance?.status)),
          avatar: attendance?.pending ?? false
              ? const Icon(Icons.cloud_upload, size: 16)
              : null,
        ),
      ),
    );
  }
}
