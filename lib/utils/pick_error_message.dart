import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/widgets/icloud_download_dialog.dart';

/// Plain-language reason for a failed pick or import; the raw error goes to
/// the logs and analytics only.
String pickErrorMessage(AppLocalizations l10n, Object error) {
  if (error is ICloudDownloadFailed) return l10n.icloudDownloadFailed;
  if (error.toString().contains('empty_video')) return l10n.videoPickEmpty;
  return l10n.videoPickFailed;
}
