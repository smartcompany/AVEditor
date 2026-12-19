import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

enum ICloudDownloadResult { ready, cancelled, failed }

/// Thrown when a picked library item stays in iCloud (offline, or the
/// download failed), so pick screens can show a clear reason.
class ICloudDownloadFailed implements Exception {
  const ICloudDownloadFailed();

  static const code = 'icloud_download_failed';

  @override
  String toString() => code;
}

/// Downloads library items that are only in iCloud, with a progress dialog
/// and a cancel button. Photos would otherwise fetch them silently, so a long
/// clip looked frozen and an offline pick failed with no reason.
class ICloudDownloadDialog extends StatefulWidget {
  const ICloudDownloadDialog._({required this.assets});

  final List<AssetEntity> assets;

  /// [ICloudDownloadResult.ready] when every item is on the device (right
  /// away when nothing needs downloading, and always off iOS).
  static Future<ICloudDownloadResult> ensureLocal(
    BuildContext context,
    List<AssetEntity> assets, {
    required String source,
  }) async {
    if (!Platform.isIOS || assets.isEmpty) return ICloudDownloadResult.ready;
    final remote = <AssetEntity>[];
    for (final asset in assets) {
      if (!await _isLocal(asset)) remote.add(asset);
    }
    if (remote.isEmpty) return ICloudDownloadResult.ready;
    if (!context.mounted) return ICloudDownloadResult.cancelled;

    final started = DateTime.now();
    final result =
        await showDialog<ICloudDownloadResult>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ICloudDownloadDialog._(assets: remote),
        ) ??
        ICloudDownloadResult.cancelled;
    AnalyticsService.instance.log('icloud_download', {
      'source': source,
      'count': remote.length,
      'result': result.name,
      'secs': DateTime.now().difference(started).inSeconds,
    });
    return result;
  }

  static Future<bool> _isLocal(AssetEntity asset) async {
    try {
      return await asset.isLocallyAvailable();
    } catch (error) {
      // Unknown: download through the dialog, which also works for local
      // items, rather than risk a silent wait.
      avEditorLog('icloud local check failed id=${asset.id}: $error');
      return false;
    }
  }

  @override
  State<ICloudDownloadDialog> createState() => _ICloudDownloadDialogState();
}

class _ICloudDownloadDialogState extends State<ICloudDownloadDialog> {
  int _index = 0;
  double _progress = 0;
  bool _closed = false;
  PMCancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    unawaited(_downloadAll());
  }

  Future<void> _downloadAll() async {
    for (var i = 0; i < widget.assets.length; i++) {
      if (_closed) return;
      setState(() {
        _index = i;
        _progress = 0;
      });
      final ok = await _download(widget.assets[i]);
      if (_closed) return;
      if (!ok) {
        _close(ICloudDownloadResult.failed);
        return;
      }
    }
    _close(ICloudDownloadResult.ready);
  }

  Future<bool> _download(AssetEntity asset) async {
    final handler = PMProgressHandler();
    final token = PMCancelToken();
    _cancelToken = token;
    final sub = handler.stream.listen((state) {
      if (!mounted || _closed) return;
      setState(() => _progress = state.progress.clamp(0.0, 1.0));
    });
    try {
      // Same rendition the import resolves next (asset.file), so that call
      // then reads the downloaded copy right away.
      final file = await asset.loadFile(
        isOrigin: false,
        progressHandler: handler,
        cancelToken: token,
      );
      return file != null && await file.exists() && await file.length() > 0;
    } catch (error) {
      avEditorLog('icloud download failed id=${asset.id}: $error');
      return false;
    } finally {
      await sub.cancel();
    }
  }

  void _cancel() {
    unawaited(_cancelToken?.cancelRequest());
    _close(ICloudDownloadResult.cancelled);
  }

  void _close(ICloudDownloadResult result) {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final total = widget.assets.length;
    final percent = (_progress * 100).round();
    final status = total > 1
        ? l10n.icloudDownloadProgressMany(_index + 1, total, percent)
        : l10n.icloudDownloadProgress(percent);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(l10n.icloudDownloadTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.icloudDownloadBody,
              style: const TextStyle(color: AppTheme.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              color: AppTheme.accent,
            ),
            const SizedBox(height: 8),
            Text(status, style: const TextStyle(color: AppTheme.ink)),
          ],
        ),
        actions: [
          TextButton(onPressed: _cancel, child: Text(l10n.cancel)),
        ],
      ),
    );
  }
}
