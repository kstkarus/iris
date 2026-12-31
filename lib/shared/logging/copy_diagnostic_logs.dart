import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/logging/app_log.dart';

/// Copies the sanitized in-memory diagnostic report to the clipboard and shows
/// a short confirmation snackbar when a [ScaffoldMessenger] is available.
Future<void> copyDiagnosticLogs(
  BuildContext context, {
  String? appVersion,
}) async {
  final l10n = AppLocalizations.of(context);
  final platform = Theme.of(context).platform.name;
  final report = appLog.formatReport(
    appVersion: appVersion,
    platform: platform,
  );
  await Clipboard.setData(ClipboardData(text: report));
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l10n.commonLogsCopied)));
}
