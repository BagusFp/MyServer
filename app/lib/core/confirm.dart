import 'package:flutter/material.dart';

import 'l10n.dart';
import 'theme.dart';

/// Dialog konfirmasi konsisten untuk aksi berisiko.
Future<bool> confirmRisk(
  BuildContext context, {
  required String title,
  String body = '',
  Widget? bodyWidget,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = true,
  bool barrierDismissible = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: bodyWidget ?? Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel ?? L10n.t('common.cancel')),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: Palette.rose)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// SnackBar konsisten.
void snack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message), action: action));
}
