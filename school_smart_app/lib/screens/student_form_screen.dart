import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../providers.dart';
import '../widgets/class_picker.dart';
import '../widgets/common.dart';

class StudentFormScreen extends ConsumerStatefulWidget {
  const StudentFormScreen({required this.classes, this.student, super.key});

  final List<ClassRow> classes;
  final StudentDetails? student;

  @override
  ConsumerState<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends ConsumerState<StudentFormScreen> {
  late final _initial = widget.student;
  late final _name = TextEditingController(text: _initial?.fullName);
  late final _email = TextEditingController(text: _initial?.email);
  late final _phone = TextEditingController(text: _initial?.phone);
  late final _address = TextEditingController(text: _initial?.address);
  late final _parentName = TextEditingController(text: _initial?.parentName);
  late final _parentPhone = TextEditingController(text: _initial?.parentPhone);
  late final _parentEmail = TextEditingController(text: _initial?.parentEmail);
  late String? _classId =
      _initial?.classId ??
      (widget.classes.length == 1 ? widget.classes.single.id : null);
  late String? _birthday = _initial?.dateOfBirth;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _email,
      _phone,
      _address,
      _parentName,
      _parentPhone,
      _parentEmail,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(apiProvider)
        .saveStudent(
          StudentDetails(
            id: _initial?.id ?? '',
            fullName: _name.text,
            classId: _classId!,
            dateOfBirth: _birthday,
            email: _email.text,
            phone: _phone.text,
            address: _address.text,
            parentName: _parentName.text,
            parentPhone: _parentPhone.text,
            parentEmail: _parentEmail.text,
          ),
        );
    await ref.read(syncProvider.notifier).run();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(_birthday ?? '') ?? DateTime(now.year - 12),
      firstDate: DateTime(now.year - 40),
      lastDate: now,
    );
    if (day != null) setState(() => _birthday = dayKey(day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final complete = _name.text.trim().isNotEmpty && _classId != null;
    Widget field(
      TextEditingController controller,
      String label, [
      TextInputType? type,
    ]) => TextField(
      controller: controller,
      keyboardType: type,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_initial == null ? l10n.addNewStudent : l10n.edit),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            field(_name, l10n.name, TextInputType.name),
            ClassPicker(
              classes: widget.classes,
              selected: _classId,
              onChanged: (id) => setState(() => _classId = id),
            ),
            OutlinedButton.icon(
              onPressed: _pickBirthday,
              icon: const Icon(Icons.cake),
              label: Text(_birthday ?? l10n.dateOfBirth),
            ),
            field(_email, l10n.email, TextInputType.emailAddress),
            field(_phone, l10n.phone, TextInputType.phone),
            field(_address, l10n.address, TextInputType.streetAddress),
            field(_parentName, l10n.parentName, TextInputType.name),
            field(_parentPhone, l10n.parentPhone, TextInputType.phone),
            field(_parentEmail, l10n.parentEmail, TextInputType.emailAddress),
            SubmitButton(label: l10n.save, onSubmit: complete ? _save : null),
          ],
        ),
      ),
    );
  }
}
