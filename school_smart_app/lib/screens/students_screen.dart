import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'student_details_screen.dart';
import 'student_form_screen.dart';

class StudentsScreen extends ConsumerStatefulWidget {
  const StudentsScreen({super.key});

  @override
  ConsumerState<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends ConsumerState<StudentsScreen> {
  String _search = '';
  String? _classId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final classes = ref.watch(classesProvider).value ?? const <ClassRow>[];
    final names = {for (final c in classes) c.id: c.name};
    final roster = ref.watch(
      rosterProvider((classId: _classId, day: dayKey(DateTime.now()))),
    );
    return Scaffold(
      floatingActionButton: classes.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: l10n.addNewStudent,
              onPressed: () =>
                  context.open<void>(StudentFormScreen(classes: classes)),
              child: const Icon(Icons.person_add),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              onChanged: (value) =>
                  setState(() => _search = value.trim().toLowerCase()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: l10n.searchStudents,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.allGrades),
                  selected: _classId == null,
                  onSelected: (_) => setState(() => _classId = null),
                ),
                for (final c in classes)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: _classId == c.id,
                    onSelected: (_) => setState(() => _classId = c.id),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              value: roster,
              builder: (entries) {
                final found = [
                  for (final e in entries)
                    if (e.student.fullName.toLowerCase().contains(_search) ||
                        e.student.code.toLowerCase().contains(_search))
                      e,
                ];
                if (found.isEmpty) {
                  return Center(child: Text(l10n.noStudentsFound));
                }
                return ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (_, index) {
                    final entry = found[index];
                    return ListTile(
                      leading: Icon(
                        Icons.face,
                        color: entry.enrolled ? Colors.green : Colors.grey,
                      ),
                      title: Text(entry.student.fullName),
                      subtitle: Text(
                        '${entry.student.code} · '
                        '${names[entry.student.classId] ?? ''}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.open<void>(
                        StudentDetailsScreen(
                          studentId: entry.student.id,
                          classes: classes,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
