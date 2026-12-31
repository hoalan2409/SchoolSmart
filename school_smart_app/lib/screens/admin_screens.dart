import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../widgets/common.dart';

typedef FormFieldSpec = ({String label, bool secret});

class FormDialog extends StatefulWidget {
  const FormDialog({
    required this.title,
    required this.fields,
    required this.onSubmit,
    this.initial = const [],
    super.key,
  });

  final String title;
  final List<FormFieldSpec> fields;
  final List<String> initial;
  final Future<void> Function(List<String> values) onSubmit;

  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  late final _controllers = [
    for (final (i, _) in widget.fields.indexed)
      TextEditingController(text: widget.initial.elementAtOrNull(i)),
  ];
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    try {
      await widget.onSubmit([for (final c in _controllers) c.text]);
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = describeError(context.l10n, error));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          for (final (i, field) in widget.fields.indexed)
            TextField(
              controller: _controllers[i],
              obscureText: field.secret,
              autocorrect: !field.secret,
              decoration: InputDecoration(labelText: field.label),
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      SubmitButton(label: context.l10n.save, onSubmit: _submit),
    ],
  );
}

class ManageClassesScreen extends ConsumerWidget {
  const ManageClassesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final api = ref.watch(apiProvider);
    Future<void> changed() async {
      ref.invalidate(adminClassesProvider);
      await ref.read(syncProvider.notifier).run();
    }

    void edit({SchoolClass? existing}) => showDialog<void>(
      context: context,
      builder: (_) => FormDialog(
        title: existing == null ? l10n.addNewGrade : l10n.edit,
        fields: [(label: l10n.name, secret: false)],
        initial: [?existing?.name],
        onSubmit: (values) async {
          await (existing == null
              ? api.createClass(values.single)
              : api.updateClass(existing.id, name: values.single));
          await changed();
        },
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.manageClasses)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.addNewGrade,
        onPressed: edit,
        child: const Icon(Icons.add),
      ),
      body: AsyncBody(
        value: ref.watch(adminClassesProvider),
        onRetry: () => ref.invalidate(adminClassesProvider),
        builder: (classes) => ListView(
          children: [
            for (final c in classes)
              ListTile(
                enabled: c.isActive,
                title: Text(c.name),
                subtitle: Text(l10n.studentCount(c.studentCount)),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => _TeachersDialog(schoolClass: c),
                ),
                trailing: PopupMenuButton<VoidCallback>(
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () => edit(existing: c),
                      child: Text(l10n.edit),
                    ),
                    PopupMenuItem(
                      value: () async {
                        try {
                          await api.updateClass(c.id, isActive: !c.isActive);
                          await changed();
                        } on Exception catch (error) {
                          if (context.mounted) {
                            context.notify(describeError(l10n, error));
                          }
                        }
                      },
                      child: Text(c.isActive ? l10n.archive : l10n.restore),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TeachersDialog extends ConsumerStatefulWidget {
  const _TeachersDialog({required this.schoolClass});

  final SchoolClass schoolClass;

  @override
  ConsumerState<_TeachersDialog> createState() => _TeachersDialogState();
}

class _TeachersDialogState extends ConsumerState<_TeachersDialog> {
  late final _assigned = ref
      .read(apiProvider)
      .classTeachers(widget.schoolClass.id);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder(
      future: _assigned,
      builder: (context, snapshot) {
        final selected = snapshot.data;
        final error = snapshot.error;
        return AlertDialog(
          title: Text(l10n.teachersOf(widget.schoolClass.name)),
          content: SizedBox(
            width: double.maxFinite,
            child: error != null
                ? Text(describeError(l10n, error))
                : selected == null
                ? const LinearProgressIndicator()
                : AsyncBody(
                    value: ref.watch(usersProvider),
                    builder: (users) => ListView(
                      shrinkWrap: true,
                      children: [
                        for (final u in users.where((u) => !u.isAdmin))
                          CheckboxListTile(
                            title: Text(u.fullName),
                            subtitle: Text(u.username),
                            value: selected.contains(u.id),
                            onChanged: (on) => setState(
                              () => on ?? false
                                  ? selected.add(u.id)
                                  : selected.remove(u.id),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            SubmitButton(
              label: l10n.save,
              onSubmit: selected == null
                  ? null
                  : () async {
                      await ref
                          .read(apiProvider)
                          .setClassTeachers(widget.schoolClass.id, selected);
                      if (context.mounted) Navigator.pop(context);
                    },
            ),
          ],
        );
      },
    );
  }
}

class ManageUsersScreen extends ConsumerWidget {
  const ManageUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final api = ref.watch(apiProvider);
    final me = ref.watch(sessionProvider).value;
    void changed() => ref.invalidate(usersProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.manageUsers)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.addUser,
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => FormDialog(
            title: l10n.addUser,
            fields: [
              (label: l10n.username, secret: false),
              (label: l10n.name, secret: false),
              (label: l10n.password, secret: true),
            ],
            onSubmit: (values) async {
              await api.createUser(
                username: values[0],
                fullName: values[1],
                password: values[2],
                role: 'teacher',
              );
              changed();
            },
          ),
        ),
        child: const Icon(Icons.person_add),
      ),
      body: AsyncBody(
        value: ref.watch(usersProvider),
        onRetry: changed,
        builder: (users) => ListView(
          children: [
            for (final u in users)
              ListTile(
                title: Text(u.fullName),
                subtitle: Text(
                  '${u.username} · ${u.isAdmin ? l10n.admin : l10n.teacher}'
                  '${u.isActive ? '' : ' · ${l10n.inactive}'}',
                ),
                trailing: u.id == me?.id
                    ? null
                    : PopupMenuButton<VoidCallback>(
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: () => showDialog<void>(
                              context: context,
                              builder: (_) => FormDialog(
                                title: l10n.resetPassword,
                                fields: [
                                  (label: l10n.newPassword, secret: true),
                                ],
                                onSubmit: (values) => api.updateUser(
                                  u.id,
                                  password: values.single,
                                ),
                              ),
                            ),
                            child: Text(l10n.resetPassword),
                          ),
                          PopupMenuItem(
                            value: () async {
                              try {
                                await api.updateUser(
                                  u.id,
                                  isActive: !u.isActive,
                                );
                                changed();
                              } on Exception catch (error) {
                                if (context.mounted) {
                                  context.notify(describeError(l10n, error));
                                }
                              }
                            },
                            child: Text(
                              u.isActive ? l10n.deactivate : l10n.activate,
                            ),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
