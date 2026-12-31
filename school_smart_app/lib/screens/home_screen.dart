import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'attendance_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
import 'students_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({required this.user, super.key});

  final User user;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(syncProvider.notifier).run(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.watch(syncProvider);
    final database = ref.watch(databaseProvider);
    final titles = [
      l10n.appTitle,
      l10n.attendance,
      l10n.students,
      l10n.reports,
      l10n.settings,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_tab]), actions: const [SyncButton()]),
      body: AsyncBody(
        value: database,
        builder: (_) => switch (_tab) {
          0 => _Dashboard(
            user: widget.user,
            onTakeAttendance: () => setState(() => _tab = 1),
          ),
          1 => const AttendanceScreen(),
          2 => const StudentsScreen(),
          3 => const ReportScreen(),
          _ => SettingsScreen(user: widget.user),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard),
            label: l10n.overview,
          ),
          NavigationDestination(
            icon: const Icon(Icons.fact_check),
            label: l10n.attendance,
          ),
          NavigationDestination(
            icon: const Icon(Icons.people),
            label: l10n.students,
          ),
          NavigationDestination(
            icon: const Icon(Icons.analytics),
            label: l10n.reports,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings),
            label: l10n.settings,
          ),
        ],
      ),
    );
  }
}

class SyncButton extends ConsumerWidget {
  const SyncButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingCountProvider).value ?? 0;
    final phase = ref.watch(syncProvider);
    return IconButton(
      tooltip: context.l10n.syncNow,
      onPressed: phase == SyncPhase.running
          ? null
          : () => ref.read(syncProvider.notifier).run(),
      icon: Badge(
        isLabelVisible: pending > 0,
        label: Text('$pending'),
        child: Icon(switch (phase) {
          SyncPhase.running => Icons.sync,
          SyncPhase.offline => Icons.cloud_off,
          SyncPhase.failed => Icons.sync_problem,
          SyncPhase.idle => Icons.cloud_done,
        }),
      ),
    );
  }
}

class _Dashboard extends ConsumerWidget {
  const _Dashboard({required this.user, required this.onTakeAttendance});

  final User user;
  final VoidCallback onTakeAttendance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final roster = ref.watch(
      rosterProvider((classId: null, day: dayKey(DateTime.now()))),
    );
    final synced = ref.watch(syncStateProvider).value?.syncedAt;
    final rejected = ref.watch(rejectedCountProvider).value ?? 0;
    return AsyncBody(
      value: roster,
      builder: (entries) {
        int count(String? status) =>
            entries.where((e) => e.attendance?.status == status).length;
        final attended = count('present') + count('late');
        final cards = [
          (l10n.totalStudents, '${entries.length}', Icons.people, Colors.blue),
          (l10n.present, '${count('present')}', Icons.check, Colors.green),
          (l10n.late, '${count('late')}', Icons.schedule, Colors.orange),
          (l10n.absent, '${count('absent')}', Icons.close, Colors.red),
          (l10n.notMarked, '${count(null)}', Icons.help_outline, Colors.grey),
          (
            l10n.attendanceRate,
            entries.isEmpty ? '–' : '${attended * 100 ~/ entries.length}%',
            Icons.trending_up,
            Colors.purple,
          ),
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              l10n.greeting(user.fullName),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              synced == null
                  ? l10n.neverSynced
                  : l10n.lastSynced(
                      DateTime.fromMicrosecondsSinceEpoch(synced),
                    ),
            ),
            if (rejected > 0)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.warning),
                  title: Text(l10n.rejectedRecords(rejected)),
                ),
              ),
            const SizedBox(height: 16),
            GridView.extent(
              maxCrossAxisExtent: 200,
              childAspectRatio: 1.4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final (label, value, icon, color) in cards)
                  Card(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: color),
                        Text(
                          value,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(label, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onTakeAttendance,
              icon: const Icon(Icons.fact_check),
              label: Text(l10n.takeAttendance),
            ),
          ],
        );
      },
    );
  }
}
