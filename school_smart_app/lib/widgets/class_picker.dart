import 'package:flutter/material.dart';

import '../data/database.dart';
import 'common.dart';

class ClassPicker extends StatelessWidget {
  const ClassPicker({
    required this.classes,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<ClassRow> classes;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey((selected, classes.length)),
    initialValue: classes.any((c) => c.id == selected) ? selected : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: context.l10n.grade),
    items: [
      for (final c in classes)
        DropdownMenuItem(value: c.id, child: Text(c.name)),
    ],
    onChanged: onChanged,
  );
}
