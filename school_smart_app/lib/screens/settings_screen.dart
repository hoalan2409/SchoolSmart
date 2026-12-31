import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'admin_screens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({required this.user, super.key});

  final User user;

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    await ref.read(syncProvider.notifier).run();
    final database = await ref.read(databaseProvider.future);
    final unsent = await database.watchPendingCount().first;
    if (!context.mounted) return;
    final confirmed = await confirm(
      context,
      title: l10n.logout,
      message: unsent == 0 ? l10n.logoutMessage : l10n.logoutUnsent(unsent),
    );
    if (confirmed) await ref.read(sessionProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: const Icon(Icons.person),
          title: Text(user.fullName),
          subtitle: Text(
            '${user.username} · ${user.isAdmin ? l10n.admin : l10n.teacher}',
          ),
        ),
        if (user.isAdmin) ...[
          ListTile(
            leading: const Icon(Icons.class_),
            title: Text(l10n.manageClasses),
            onTap: () => context.open<void>(const ManageClassesScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts),
            title: Text(l10n.manageUsers),
            onTap: () => context.open<void>(const ManageUsersScreen()),
          ),
        ],
        const Divider(),
        Text(l10n.language, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'vi', label: Text('Tiếng Việt')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {ref.watch(localeProvider).languageCode},
          onSelectionChanged: (value) =>
              ref.read(localeProvider.notifier).select(value.single),
        ),
        const SizedBox(height: 16),
        Text(l10n.theme, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment(value: ThemeMode.light, label: Text(l10n.light)),
            ButtonSegment(value: ThemeMode.dark, label: Text(l10n.dark)),
            ButtonSegment(value: ThemeMode.system, label: Text(l10n.system)),
          ],
          selected: {ref.watch(themeProvider)},
          onSelectionChanged: (value) =>
              ref.read(themeProvider.notifier).select(value.single),
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.password),
          title: Text(l10n.changePassword),
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => FormDialog(
              title: l10n.changePassword,
              fields: [
                (label: l10n.currentPassword, secret: true),
                (label: l10n.newPassword, secret: true),
              ],
              onSubmit: (values) =>
                  ref.read(apiProvider).changePassword(values[0], values[1]),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: Text(l10n.logout),
          onTap: () => _logout(context, ref),
        ),
      ],
    );
  }
}
