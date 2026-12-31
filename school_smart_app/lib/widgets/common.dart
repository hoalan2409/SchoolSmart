import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../l10n/app_localizations.dart';

extension ContextX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;

  void notify(String message) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<T?> open<T>(Widget screen) =>
      Navigator.of(this).push(MaterialPageRoute<T>(builder: (_) => screen));
}

String describeError(AppLocalizations l10n, Object error) => switch (error) {
  ApiException(code: 'offline') => l10n.errorOffline,
  ApiException(code: 'unauthorized') => l10n.errorSessionExpired,
  ApiException(code: 'bad_credentials') => l10n.errorBadCredentials,
  ApiException(code: 'too_many_attempts') => l10n.errorTooManyAttempts,
  ApiException(code: 'forbidden' || 'not_found') => l10n.errorNoAccess,
  ApiException(code: 'invalid' || 'conflict', :final message) => message,
  _ => l10n.errorUnexpected,
};

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.confirm),
          ),
        ],
      ),
    ) ??
    false;

class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({
    required this.value,
    required this.builder,
    this.onRetry,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => switch (value) {
    AsyncValue(:final error?) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(
              describeError(context.l10n, error),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null)
              FilledButton(onPressed: onRetry, child: Text(context.l10n.retry)),
          ],
        ),
      ),
    ),
    AsyncValue(hasValue: true, :final value) => builder(value as T),
    _ => const Center(child: CircularProgressIndicator()),
  };
}

class SubmitButton extends StatefulWidget {
  const SubmitButton({required this.label, required this.onSubmit, super.key});

  final String label;
  final Future<void> Function()? onSubmit;

  @override
  State<SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<SubmitButton> {
  bool _busy = false;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await widget.onSubmit!();
    } on ApiException catch (error) {
      if (mounted) context.notify(describeError(context.l10n, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: _busy || widget.onSubmit == null ? null : _submit,
    child: _busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(widget.label),
  );
}

String statusLabel(AppLocalizations l10n, String status) => switch (status) {
  'present' => l10n.present,
  'late' => l10n.late,
  'absent' => l10n.absent,
  _ => l10n.excused,
};

Color statusColor(String? status) => switch (status) {
  'present' => Colors.green,
  'late' => Colors.orange,
  'absent' => Colors.red,
  'excused' => Colors.blueGrey,
  _ => Colors.grey,
};
