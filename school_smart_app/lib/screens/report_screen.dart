import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../providers.dart';
import '../widgets/class_picker.dart';
import '../widgets/common.dart';

typedef _ReportQuery = ({String classId, String from, String to});

final _reportProvider = FutureProvider.autoDispose
    .family<ClassReport, _ReportQuery>(
      (ref, q) => ref.watch(apiProvider).report(q.classId, q.from, q.to),
      retry: (_, _) => null,
    );

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  String? _classId;
  late DateTimeRange _range = DateTimeRange(
    start: DateUtils.addDaysToDate(DateTime.now(), -29),
    end: DateTime.now(),
  );

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      initialDateRange: _range,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: now,
    );
    if (range != null) setState(() => _range = range);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AsyncBody(
      value: ref.watch(classesProvider),
      builder: (classes) {
        if (classes.isEmpty) return Center(child: Text(l10n.noClasses));
        final query = (
          classId: classes.any((c) => c.id == _classId)
              ? _classId!
              : classes.first.id,
          from: dayKey(_range.start),
          to: dayKey(_range.end),
        );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: ClassPicker(
                classes: classes,
                selected: query.classId,
                onChanged: (id) => setState(() => _classId = id),
              ),
            ),
            TextButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range),
              label: Text('${query.from} → ${query.to}'),
            ),
            Expanded(
              child: AsyncBody(
                value: ref.watch(_reportProvider(query)),
                onRetry: () => ref.invalidate(_reportProvider(query)),
                builder: (report) => ListView(
                  children: [
                    ListTile(title: Text(l10n.daysRecorded(report.days))),
                    for (final row in report.rows)
                      ListTile(
                        title: Text(row.fullName),
                        subtitle: Text(
                          '${l10n.present} ${row.present} · '
                          '${l10n.late} ${row.late} · '
                          '${l10n.absent} ${row.absent} · '
                          '${l10n.excused} ${row.excused}',
                        ),
                        trailing: Text(
                          row.recorded == 0
                              ? '–'
                              : '${(row.present + row.late) * 100 ~/ row.recorded}%',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
