import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/notice.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/notice_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Behind the bell on Home: messages from the team, newest first.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key, this.service});

  /// Tests pass their own.
  final NoticeService? service;

  static const _routeName = 'notices';

  /// Opens the page; a tapped push may come in while it is already open.
  static Future<void> open(NavigatorState navigator, {required String from}) {
    var isOpen = false;
    navigator.popUntil((route) {
      isOpen = route.settings.name == _routeName;
      return true;
    });
    if (isOpen) return NoticeService.shared.refresh();
    AnalyticsService.instance.log('notices_open', {
      'from': from,
      'new': NoticeService.shared.hasNew,
    });
    return navigator.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: _routeName),
        builder: (_) => const NoticesScreen(),
      ),
    );
  }

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'notices';

  late final NoticeService _service = widget.service ?? NoticeService.shared;

  /// New when the page showed them; the dot stays while it is open.
  final Set<String> _new = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onChange();
      unawaited(_load());
    });
  }

  @override
  void dispose() {
    _service.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _load() async {
    await _service.refresh();
    if (mounted) setState(() => _loading = false);
  }

  void _onChange() {
    setState(() {
      _new.addAll(_service.notices.where(_service.isNew).map((n) => n.id));
    });
    unawaited(_service.markSeen());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final notices = _service.notices;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.noticesTitle)),
      body: SafeArea(
        child: notices.isEmpty
            ? Center(
                child: _loading
                    ? const CircularProgressIndicator(strokeWidth: 2.5)
                    : _Empty(
                        text: _service.failed
                            ? l10n.noticesFailed
                            : l10n.noticesEmpty,
                        onRetry: _service.failed
                            ? () {
                                setState(() => _loading = true);
                                unawaited(_load());
                              }
                            : null,
                      ),
              )
            : RefreshIndicator(
                onRefresh: _service.refresh,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpace.page),
                  itemCount: notices.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.m),
                  itemBuilder: (_, i) => _NoticeCard(
                    notice: notices[i],
                    isNew: _new.contains(notices[i].id),
                  ),
                ),
              ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice, required this.isNew});

  final Notice notice;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return Container(
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                DateFormat.yMMMd(
                  locale.toLanguageTag(),
                ).format(notice.publishedAt),
                style: AppType.caption,
              ),
              if (isNew) ...[
                const SizedBox(width: AppSpace.s),
                const NoticeDot(key: Key('notice-new')),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(notice.title(locale.languageCode), style: AppType.headline),
          const SizedBox(height: AppSpace.s),
          SelectableText(
            notice.body(locale.languageCode),
            style: TextStyle(fontSize: 15, height: 1.5, color: AppTheme.ink),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, style: AppType.caption, textAlign: TextAlign.center),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: Text(context.l10n.retry)),
      ],
    ),
  );
}

/// Something the user has not seen yet.
class NoticeDot extends StatelessWidget {
  const NoticeDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: const BoxDecoration(
      color: AppTheme.danger,
      shape: BoxShape.circle,
    ),
  );
}

/// The bell on Home, with a dot while there is a notice not seen yet.
class NoticesButton extends StatelessWidget {
  const NoticesButton({super.key, required this.onPressed, this.service});

  final VoidCallback? onPressed;
  final NoticeService? service;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final service = this.service ?? NoticeService.shared;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) => IconButton(
        key: const Key('home-notices'),
        onPressed: onPressed,
        tooltip: service.hasNew ? l10n.noticesNewTooltip : l10n.noticesTitle,
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(Icons.notifications_none_rounded),
            if (service.hasNew)
              const Positioned(
                right: 1,
                top: 1,
                child: NoticeDot(key: Key('home-notices-dot')),
              ),
          ],
        ),
      ),
    );
  }
}
