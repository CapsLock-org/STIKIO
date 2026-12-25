import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// Lance [task] derrière une boîte de progression « 3 / 12 » (la tâche y met à
/// jour le nombre de stickers faits). [onCancel] ajoute le bouton « Annuler » :
/// à la tâche de s'arrêter ; la boîte reste jusqu'à sa fin.
Future<T> runWithProgress<T>(
  BuildContext context, {
  required String label,
  required int total,
  required Future<T> Function(ValueNotifier<int> progress) task,
  VoidCallback? onCancel,
}) async {
  final progress = ValueNotifier<int>(0);
  final navigator = Navigator.of(context, rootNavigator: true);
  var cancelled = false;
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: StatefulBuilder(
          builder: (ctx, setDialog) => AlertDialog(
            content: ValueListenableBuilder<int>(
              valueListenable: progress,
              builder: (_, done, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const StikioMark(size: 48),
                  const SizedBox(height: 16),
                  Text(label, style: StikioTypography.bodyBold(ctx)),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: total == 0 ? null : done / total,
                    color: StikioColors.violet,
                    backgroundColor: StikioColors.lavande,
                  ),
                  const SizedBox(height: 8),
                  Text('$done / $total', style: StikioTypography.caption(ctx)),
                ],
              ),
            ),
            actions: onCancel == null
                ? null
                : [
                    TextButton(
                      onPressed: cancelled
                          ? null
                          : () {
                              setDialog(() => cancelled = true);
                              onCancel();
                            },
                      child: Text(ctx.l.cancel),
                    ),
                  ],
          ),
        ),
      ),
    ),
  );
  try {
    return await task(progress);
  } finally {
    if (navigator.mounted) navigator.pop();
    progress.dispose();
  }
}
