import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/notice.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/notice_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The notice board opened from Home: the list of messages from the team, newest first.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key, this.service});

  /// Tests pass their own.
  final NoticeService? service;

  static const _routeName = 'notices';

  /// Opens the list, and on top of it the notice [noticeId] of a tapped push.
  static Future<void> open(
    NavigatorState navigator, {
    required String from,
    String? noticeId,
  }) async {
    // A push may come in while the list, or a notice on it, is open.
    navigator.popUntil((route) => route.settings.name != _NoticePage.routeName);
    Route<dynamic>? list;
    navigator.popUntil((route) {
      if (route.settings.name == _routeName) list = route;
      return true;
    });
    final service = NoticeService.shared;
    if (list == null) {
      AnalyticsService.instance.log('notices_open', {
        'from': from,
        'new': service.hasNew,
      });
      final route = MaterialPageRoute<void>(
        settings: const RouteSettings(name: _routeName),
        builder: (_) => const NoticesScreen(),
      );
      list = route;
      unawaited(navigator.push(route));
    } else {
      await service.refresh();
    }
    if (noticeId == null) return;
    if (service.byId(noticeId) == null) await service.refresh();
    final notice = service.byId(noticeId);
    // Gone meanwhile, or the user went on to something else.
    if (notice == null || !list!.isCurrent) return;
    unawaited(_NoticePage.open(navigator, notice, from: from));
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
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
                  itemCount: notices.length,
                  separatorBuilder: (_, _) => const Divider(
                    height: 1,
                    thickness: 1,
                    indent: AppSpace.page,
                    endIndent: AppSpace.page,
                    color: AppTheme.hairline,
                  ),
                  itemBuilder: (_, i) => _NoticeRow(
                    notice: notices[i],
                    isNew: _new.contains(notices[i].id),
                    onTap: () => _read(notices[i]),
                  ),
                ),
              ),
      ),
    );
  }

  void _read(Notice notice) {
    setState(() => _new.remove(notice.id));
    unawaited(_NoticePage.open(Navigator.of(context), notice, from: 'list'));
  }
}

String _date(BuildContext context, Notice notice) => DateFormat.yMMMd(
  Localizations.localeOf(context).toLanguageTag(),
).format(notice.publishedAt);

/// A line of the list: title and date; the text is on [_NoticePage].
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.notice,
    required this.isNew,
    required this.onTap,
  });

  final Notice notice;
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.page,
          vertical: AppSpace.l,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notice.title(language),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.headline,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Row(
                    children: [
                      Text(_date(context, notice), style: AppType.caption),
                      if (isNew) ...[
                        const SizedBox(width: AppSpace.s),
                        const NoticeDot(key: Key('notice-new')),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.m),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }
}

/// One notice in full.
class _NoticePage extends StatefulWidget {
  const _NoticePage({required this.notice});

  final Notice notice;

  static const routeName = 'notice';

  static Future<void> open(
    NavigatorState navigator,
    Notice notice, {
    required String from,
  }) {
    AnalyticsService.instance.log('notice_read', {
      'id': notice.id,
      'from': from,
    });
    return navigator.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => _NoticePage(notice: notice),
      ),
    );
  }

  @override
  State<_NoticePage> createState() => _NoticePageState();
}

class _NoticePageState extends State<_NoticePage> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'notice';

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.s,
            AppSpace.page,
            AppSpace.xxl,
          ),
          children: [
            Text(widget.notice.title(language), style: AppType.title),
            const SizedBox(height: AppSpace.s),
            Text(_date(context, widget.notice), style: AppType.caption),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.l),
              child: Divider(height: 1, color: AppTheme.hairline),
            ),
            SelectableText(
              widget.notice.body(language),
              style: const TextStyle(
                fontSize: 16,
                height: 1.6,
                color: AppTheme.ink,
              ),
            ),
          ],
        ),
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

/// The notice board's button on Home, with a dot while there is a notice not seen yet.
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
            const Icon(Icons.article_outlined),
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
