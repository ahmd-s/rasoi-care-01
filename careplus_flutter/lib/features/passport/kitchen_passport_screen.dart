import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/care_plus_theme.dart';
import '../../core/widgets/care_widgets.dart';
import '../../data/api/passport_client.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_extensions.dart';
import '../../state/firestore_providers.dart';
import '../../state/passport_providers.dart';
import 'passport_trend.dart';

String _statusLabel(AppLocalizations t, String status) => switch (status) {
      'healthy' => t.passportStatusHealthy,
      'attention' => t.passportStatusAttention,
      'priority' => t.passportStatusPriority,
      _ => t.passportStatusCritical,
    };

ChipTone _tone(String? status) => switch (status) {
      'healthy' => ChipTone.success,
      'attention' || 'priority' => ChipTone.warning,
      'critical' => ChipTone.danger,
      _ => ChipTone.neutral,
    };

/// Ring/number colour for a status, readable on a light surface.
Color _statusColor(BuildContext context, String? status) => switch (status) {
      'healthy' => context.care.success,
      'attention' || 'priority' => context.care.warning,
      'critical' => context.scheme.error,
      _ => context.care.inkMuted,
    };

String _categoryLabel(AppLocalizations t, String category) =>
    switch (category) {
      'chimney' => t.applianceChimney,
      'hob' => t.applianceHob,
      'microwave' => t.applianceMicrowave,
      'oven' => t.applianceOtg,
      'dishwasher' => t.applianceDishwasher,
      'refrigerator' => t.applianceFridge,
      'ro_purifier' => t.appliancePurifier,
      _ => category,
    };

String _guidance(AppLocalizations t, String urgency) => switch (urgency) {
      'urgent' => t.passportGuidanceUrgent,
      'priority' => t.passportGuidancePriority,
      'soon' => t.passportGuidanceSoon,
      _ => t.passportGuidanceRoutine,
    };

String _timing(AppLocalizations t, int days) =>
    days == 0 ? t.passportAsap : t.passportWithinDays(days);

String _name(AppLocalizations t, PassportAppliance a) {
  final detail = [a.brand, if (a.model.isNotEmpty) a.model]
      .where((s) => s.isNotEmpty)
      .join(' ');
  final category = _categoryLabel(t, a.category);
  return detail.isEmpty ? category : '$category · $detail';
}

String _trendLabel(AppLocalizations t, PassportTrend trend) => switch (trend) {
      PassportTrend.improving => t.passportTrendImproving,
      PassportTrend.declining => t.passportTrendDeclining,
      PassportTrend.stable => t.passportTrendStable,
      PassportTrend.baseline => t.passportTrendBaseline,
      PassportTrend.none => t.passportTrendNone,
    };

enum _PassportTab { overview, appliances, requests }

/// The customer's own Kitchen Passport: overall and per-appliance health,
/// what needs attention, the next recommended service, the visit history and
/// their open service requests — all read from the server (and the customer's
/// own bookings), none of it computed or invented here beyond simple counts
/// and a trend taken from the real scored visits.
class KitchenPassportScreen extends ConsumerStatefulWidget {
  const KitchenPassportScreen({super.key});

  @override
  ConsumerState<KitchenPassportScreen> createState() =>
      _KitchenPassportScreenState();
}

class _KitchenPassportScreenState extends ConsumerState<KitchenPassportScreen> {
  _PassportTab _tab = _PassportTab.overview;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final async = ref.watch(kitchenPassportProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/account')),
        title: Text(t.passportTitle),
      ),
      body: SafeArea(
        top: false,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(Space.screenH),
            children: [
              EmptyState(
                glyph: '⚠',
                title: t.passportTitle,
                body: e is PassportFailure &&
                        e.kind == PassportFailureKind.signedOut
                    ? t.passportSignedOut
                    : t.passportLoadError,
                action: FilledButton(
                  onPressed: () => ref.invalidate(kitchenPassportProvider),
                  child: Text(t.passportRetry),
                ),
              ),
            ],
          ),
          data: (p) => p.appliances.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(Space.screenH),
                  children: [
                    EmptyState(
                        glyph: '▤',
                        title: t.passportEmptyTitle,
                        body: t.passportEmptyBody)
                  ],
                )
              : RefreshIndicator(
                  onRefresh: () async =>
                      ref.refresh(kitchenPassportProvider.future),
                  child: _Body(
                    p,
                    tab: _tab,
                    onTab: (tab) => setState(() => _tab = tab),
                  ),
                ),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body(this.p, {required this.tab, required this.onTab});
  final KitchenPassport p;
  final _PassportTab tab;
  final ValueChanged<_PassportTab> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.l10n;
    final requests = ref.watch(passportRequestsProvider);
    final profile = ref.watch(userProfileStreamProvider).valueOrNull;
    final name = profile?.name.trim();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Space.screenH, 16, Space.screenH, 32),
      children: [
        _Hero(p, ownerName: name == null || name.isEmpty ? null : name),
        const SizedBox(height: 14),
        _TabBar(tab: tab, onTab: onTab, requestCount: requests.length),
        const SizedBox(height: 14),
        switch (tab) {
          _PassportTab.overview => _OverviewTab(
              p,
              requestCount: requests.length,
              onOpenAppliances: () => onTab(_PassportTab.appliances),
            ),
          _PassportTab.appliances => _AppliancesTab(p),
          _PassportTab.requests => _RequestsTab(requests),
        },
        const SizedBox(height: 14),
        Text(t.passportDisclaimer,
            key: const ValueKey('passport-disclaimer'),
            style:
                context.type.bodySmall!.copyWith(fontStyle: FontStyle.italic)),
      ],
    );
  }
}

// ============================================================ HERO
/// The green banner: whose kitchen, its health ring and status, and the one
/// action a customer takes from here — requesting a service.
class _Hero extends StatelessWidget {
  const _Hero(this.p, {required this.ownerName});
  final KitchenPassport p;
  final String? ownerName;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final s = context.scheme;
    final score = p.score;
    return Container(
      key: const ValueKey('passport-kitchen-card'),
      decoration: BoxDecoration(color: s.primary, borderRadius: Radii.rLg),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(t.homePassportTitle, color: s.secondary),
        const SizedBox(height: 8),
        Text(
          ownerName == null
              ? t.passportHeroTitleNoName
              : t.passportHeroTitle(ownerName!),
          key: const ValueKey('passport-hero-title'),
          style: CareType.display(s.onPrimary, size: 26),
        ),
        const SizedBox(height: 16),
        if (score == null) ...[
          Text(t.passportNoScoreTitle,
              key: const ValueKey('passport-kitchen-noscore'),
              style: context.type.titleMedium!.copyWith(color: s.onPrimary)),
          const SizedBox(height: 4),
          Text(t.passportNoScoreBody,
              style: context.type.bodyMedium!
                  .copyWith(color: s.onPrimary.withValues(alpha: 0.82))),
        ] else
          Semantics(
            label: t.passportScoreOutOf(
                score, p.status == null ? '' : _statusLabel(t, p.status!)),
            excludeSemantics: true,
            child: Row(children: [
              _ScoreRing(
                score: score,
                size: 84,
                stroke: 8,
                progressColor: s.secondary,
                trackColor: s.onPrimary.withValues(alpha: 0.2),
                textColor: s.onPrimary,
                numberKey: const ValueKey('passport-kitchen-score'),
                showOutOf: true,
              ),
              const SizedBox(width: 16),
              Expanded(
                child:
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Eyebrow(t.passportKitchenScore, color: s.secondary),
                  const SizedBox(height: 6),
                  if (p.status != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: IntrinsicWidth(
                        child: StatusChip(_statusLabel(t, p.status!),
                            tone: _tone(p.status), height: 28),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 12),
        Text(t.passportAssessed(p.assessedCount, p.registeredCount),
            style: context.type.bodySmall!
                .copyWith(color: s.onPrimary.withValues(alpha: 0.85))),
        Text(t.passportKitchenBasis,
            style: context.type.bodySmall!
                .copyWith(color: s.onPrimary.withValues(alpha: 0.85))),
        if (p.safetyFlagged) ...[
          const SizedBox(height: 8),
          Text(t.passportSafetyFlag,
              key: const ValueKey('passport-kitchen-safety'),
              style: TextStyle(
                  color: s.onPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const ValueKey('passport-request-service'),
          style: FilledButton.styleFrom(
              backgroundColor: s.onPrimary, foregroundColor: s.primary),
          onPressed: () => context.go('/services'),
          icon: const Icon(Icons.build_circle_outlined, size: 18),
          label: Text(t.passportRequestService),
        ),
      ]),
    );
  }
}

/// A circular score gauge. The number is real (server) data; the arc is just
/// that number drawn as a fraction of 100.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({
    required this.score,
    required this.size,
    required this.stroke,
    required this.progressColor,
    required this.trackColor,
    required this.textColor,
    this.numberKey,
    this.showOutOf = false,
  });
  final int score;
  final double size;
  final double stroke;
  final Color progressColor;
  final Color trackColor;
  final Color textColor;
  final Key? numberKey;
  final bool showOutOf;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          CustomPaint(
            size: Size.square(size),
            painter: _RingPainter(
              fraction: (score.clamp(0, 100)) / 100,
              stroke: stroke,
              progress: progressColor,
              track: trackColor,
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$score',
                key: numberKey,
                style: TextStyle(
                    fontSize: size * 0.3,
                    fontWeight: FontWeight.w800,
                    height: 1,
                    color: textColor)),
            if (showOutOf)
              Text('/ 100',
                  style: TextStyle(
                      fontSize: size * 0.13,
                      height: 1.2,
                      color: textColor.withValues(alpha: 0.75))),
          ]),
        ]),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.stroke,
    required this.progress,
    required this.track,
  });
  final double fraction;
  final double stroke;
  final Color progress;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(arc, 0, math.pi * 2, false, base);
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = progress;
    canvas.drawArc(arc, -math.pi / 2, math.pi * 2 * fraction, false, fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction ||
      old.progress != progress ||
      old.track != track ||
      old.stroke != stroke;
}

// ============================================================ TABS
class _TabBar extends StatelessWidget {
  const _TabBar(
      {required this.tab, required this.onTab, required this.requestCount});
  final _PassportTab tab;
  final ValueChanged<_PassportTab> onTab;
  final int requestCount;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final labels = {
      _PassportTab.overview: t.passportTabOverview,
      _PassportTab.appliances: t.passportTabAppliances,
      _PassportTab.requests: t.passportTabRequests,
    };
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.scheme.surface,
        borderRadius: Radii.rMd,
        border: Border.all(color: context.care.hairline),
      ),
      child: Row(children: [
        for (final item in _PassportTab.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: tab == item,
              label: labels[item],
              excludeSemantics: true,
              onTap: () => onTab(item),
              child: InkWell(
                key: ValueKey('passport-tab-${item.name}'),
                borderRadius: Radii.rMd,
                onTap: () => onTab(item),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  decoration: BoxDecoration(
                    color: tab == item
                        ? context.scheme.primaryContainer
                        : Colors.transparent,
                    borderRadius: Radii.rMd,
                  ),
                  child: Text(
                    item == _PassportTab.requests && requestCount > 0
                        ? '${labels[item]} · $requestCount'
                        : labels[item]!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            tab == item ? FontWeight.w800 : FontWeight.w600,
                        color: tab == item
                            ? context.scheme.onPrimaryContainer
                            : context.scheme.onSurface),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

// ============================================================ OVERVIEW
class _OverviewTab extends StatelessWidget {
  const _OverviewTab(this.p,
      {required this.requestCount, required this.onOpenAppliances});
  final KitchenPassport p;
  final int requestCount;
  final VoidCallback onOpenAppliances;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final byId = {for (final a in p.appliances) a.id: a};
    final attention = [
      for (final id in p.needsAttention)
        if (byId[id] != null) byId[id]!
    ];
    final next = p.nextService;
    final due = appliancesDueWithin(p);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _StatTile(
            key: const ValueKey('passport-tile-score'),
            icon: Icons.shield_outlined,
            label: t.passportTileScore,
            value: p.score == null ? '—' : '${p.score}/100',
            sub: p.status == null ? '' : _statusLabel(t, p.status!),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            key: const ValueKey('passport-tile-appliances'),
            icon: Icons.kitchen_outlined,
            label: t.passportTileAppliances,
            value: '${p.registeredCount}',
            sub: due == 0
                ? t.passportTileAppliancesNoneDue
                : t.passportTileAppliancesDue(due),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _StatTile(
            key: const ValueKey('passport-tile-next'),
            icon: Icons.event_outlined,
            label: t.passportTileNextService,
            value: next == null ? '—' : _timing(t, next.estimatedDays),
            sub: next == null ? t.passportTileNoNext : _guidance(t, next.urgency),
            small: true,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            key: const ValueKey('passport-tile-requests'),
            icon: Icons.chat_bubble_outline,
            label: t.passportTileRequests,
            value: '$requestCount',
            sub: t.passportTileRequestsSub,
          ),
        ),
      ]),
      if (next != null) ...[
        const SizedBox(height: 12),
        CareCard(
          key: const ValueKey('passport-next-service'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Eyebrow(t.passportNextService),
            const SizedBox(height: 8),
            Text(_guidance(t, next.urgency), style: context.type.titleSmall),
            const SizedBox(height: 4),
            Text(_timing(t, next.estimatedDays), style: context.type.bodyMedium),
            if (byId[next.applianceId] != null) ...[
              const SizedBox(height: 4),
              Text(t.passportForAppliance(_name(t, byId[next.applianceId]!)),
                  style: context.type.bodySmall),
            ],
          ]),
        ),
      ],
      SectionHeader(t.passportHealthTitle),
      Text(t.passportHealthSub, style: context.type.bodySmall),
      const SizedBox(height: 10),
      for (final a in p.appliances) ...[
        _HealthRow(a, onTap: onOpenAppliances),
        const SizedBox(height: 8),
      ],
      if (attention.isNotEmpty) ...[
        SectionHeader(t.passportNeedsAttention),
        for (final a in attention)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: CareCard(
              key: ValueKey('passport-attention-${a.id}'),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text(_name(t, a),
                              style: context.type.titleSmall)),
                      if (a.status != null)
                        StatusChip(_statusLabel(t, a.status!),
                            tone: _tone(a.status), height: 26),
                    ]),
                    if (a.attentionItems.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(t.passportFlaggedItems(a.attentionItems.join(', ')),
                          style: context.type.bodySmall),
                    ],
                    if (a.safetyFlagged) ...[
                      const SizedBox(height: 6),
                      Text(t.passportSafetyFlag,
                          style: TextStyle(
                              color: context.scheme.error,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                    ],
                  ]),
            ),
          ),
      ],
      if (p.score != null) ...[
        const SizedBox(height: 6),
        Container(
          key: const ValueKey('passport-status-band'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.care.successContainer,
            borderRadius: Radii.rMd,
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Eyebrow(t.passportStatusBand),
                const SizedBox(height: 4),
                if (p.status != null)
                  Text(_statusLabel(t, p.status!),
                      style: context.type.titleSmall),
              ]),
            ),
            Text('${p.score}/100',
                style: CareType.mono(context.scheme.onSurface,
                    size: 16, w: FontWeight.w700)),
          ]),
        ),
      ],
    ]);
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    this.small = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final bool small;

  @override
  Widget build(BuildContext context) => CareCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: context.scheme.primaryContainer,
                borderRadius: BorderRadius.circular(10)),
            child:
                Icon(icon, size: 18, color: context.scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 10),
          Text(label, style: context.type.bodySmall),
          const SizedBox(height: 2),
          Text(value,
              style: small
                  ? context.type.titleSmall
                  : context.type.titleLarge!
                      .copyWith(fontWeight: FontWeight.w800)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, style: context.type.bodySmall),
          ],
        ]),
      );
}

class _HealthRow extends StatelessWidget {
  const _HealthRow(this.a, {required this.onTap});
  final PassportAppliance a;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final score = a.score;
    final color = _statusColor(context, a.status);
    final next = a.nextService;
    return CareCard(
      key: ValueKey('passport-health-${a.id}'),
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_name(t, a), style: context.type.titleSmall),
            if (next != null) ...[
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IntrinsicWidth(
                  child: StatusChip(
                      next.estimatedDays == 0
                          ? t.passportAsap
                          : t.passportDueBadge(next.estimatedDays),
                      tone: ChipTone.warning,
                      height: 22),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(width: 10),
        if (score == null || a.notEnoughChecks)
          Flexible(
            child: Text(t.passportNotEnoughChecks,
                textAlign: TextAlign.end, style: context.type.bodySmall),
          )
        else ...[
          _ScoreRing(
            score: score,
            size: 46,
            stroke: 5,
            progressColor: color,
            trackColor: context.care.hairline,
            textColor: context.scheme.onSurface,
          ),
          if (a.status != null) ...[
            const SizedBox(width: 8),
            Text(_statusLabel(t, a.status!),
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
          ],
        ],
        const SizedBox(width: 4),
        Icon(Icons.chevron_right, size: 18, color: context.care.inkMuted),
      ]),
    );
  }
}

// ============================================================ APPLIANCES
class _AppliancesTab extends StatelessWidget {
  const _AppliancesTab(this.p);
  final KitchenPassport p;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final a in p.appliances) ...[
        _ApplianceCard(a),
        const SizedBox(height: 10),
      ],
      SectionHeader(t.passportTrendTitle),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final a in p.appliances) _TrendTile(a),
      ]),
    ]);
  }
}

class _TrendTile extends StatelessWidget {
  const _TrendTile(this.a);
  final PassportAppliance a;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final trend = passportTrendOf(a);
    final score = a.score;
    final width = (MediaQuery.sizeOf(context).width - Space.screenH * 2 - 10) / 2;
    return SizedBox(
      width: width,
      child: CareCard(
        key: ValueKey('passport-trend-${a.id}'),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_categoryLabel(t, a.category), style: context.type.titleSmall),
          const SizedBox(height: 6),
          Text(score == null || a.notEnoughChecks ? '—' : '$score/100',
              style: context.type.titleLarge!
                  .copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(_trendLabel(t, trend),
              key: ValueKey('passport-trend-label-${a.id}'),
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: switch (trend) {
                    PassportTrend.improving => context.care.success,
                    PassportTrend.declining => context.scheme.error,
                    _ => context.care.inkMuted,
                  })),
          if (a.nextService != null) ...[
            const SizedBox(height: 4),
            Text(_timing(t, a.nextService!.estimatedDays),
                style: context.type.bodySmall),
          ],
        ]),
      ),
    );
  }
}

class _ApplianceCard extends StatelessWidget {
  const _ApplianceCard(this.a);
  final PassportAppliance a;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.yMMMd(locale);
    final score = a.score;
    return CareCard(
      key: ValueKey('passport-appliance-${a.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_name(t, a), style: context.type.titleSmall),
        const SizedBox(height: 8),
        if (score == null || a.notEnoughChecks)
          Text(t.passportNotEnoughChecks,
              key: ValueKey('passport-noscore-${a.id}'),
              style: context.type.bodyMedium)
        else
          Semantics(
            label: t.passportScoreOutOf(
                score, a.status == null ? '' : _statusLabel(t, a.status!)),
            excludeSemantics: true,
            child: Row(children: [
              Text('$score',
                  key: ValueKey('passport-score-${a.id}'),
                  style: context.type.headlineSmall),
              const SizedBox(width: 4),
              Text('/ 100', style: context.type.bodySmall),
              const SizedBox(width: 12),
              if (a.status != null)
                StatusChip(_statusLabel(t, a.status!),
                    tone: _tone(a.status), height: 26),
            ]),
          ),
        const SizedBox(height: 6),
        if (a.checksTotal > 0)
          Text(t.passportChecksTested(a.checksTested, a.checksTotal),
              style: context.type.bodySmall),
        if (score != null && !a.notEnoughChecks)
          Text(
              a.includesPhotoReview
                  ? t.passportBasisPhoto
                  : t.passportBasisTechnician,
              style: context.type.bodySmall),
        if (a.attentionItems.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(t.passportFlaggedItems(a.attentionItems.join(', ')),
              style: context.type.bodySmall),
        ],
        if (a.safetyFlagged) ...[
          const SizedBox(height: 6),
          Text(t.passportSafetyFlag,
              style: TextStyle(
                  color: context.scheme.error,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ],
        if (a.nextService != null) ...[
          const SizedBox(height: 8),
          Text(
              '${_guidance(t, a.nextService!.urgency)} ${_timing(t, a.nextService!.estimatedDays)}.',
              style: context.type.bodySmall),
        ],
        // The tile paints ink on the nearest Material; the card behind it has
        // a background, so give it its own transparent one.
        Material(
            type: MaterialType.transparency,
            child: Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: ValueKey('passport-history-${a.id}'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text(t.passportHistory, style: context.type.labelLarge),
                children: [
                  if (a.history.isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(t.passportHistoryEmpty,
                            style: context.type.bodySmall),
                      ),
                    )
                  else
                    for (final v in a.history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(v.serviceName ?? '',
                                          style: context.type.bodyMedium),
                                      if (v.date != null)
                                        Text(date.format(v.date!.toLocal()),
                                            style: context.type.bodySmall),
                                    ]),
                              ),
                              Text(
                                  v.score == null
                                      ? t.passportHistoryNotScored
                                      : t.passportHistoryScore(v.score!),
                                  style: context.type.bodySmall),
                              if (v.status != null) ...[
                                const SizedBox(width: 8),
                                StatusChip(_statusLabel(t, v.status!),
                                    tone: _tone(v.status), height: 24),
                              ],
                            ]),
                      ),
                ],
              ),
            )),
      ]),
    );
  }
}

// ============================================================ REQUESTS
class _RequestsTab extends StatelessWidget {
  const _RequestsTab(this.requests);
  final List<Booking> requests;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(t.passportRequestsTitle, style: context.type.titleMedium)),
        FilledButton.icon(
          key: const ValueKey('passport-new-request'),
          onPressed: () => context.go('/services'),
          icon: const Icon(Icons.add, size: 18),
          label: Text(t.passportNewRequest),
        ),
      ]),
      const SizedBox(height: 12),
      if (requests.isEmpty)
        EmptyState(
          glyph: '◌',
          title: t.passportRequestsEmptyTitle,
          body: t.passportRequestsEmptyBody,
        )
      else ...[
        for (final b in requests) ...[
          CareCard(
            key: ValueKey('passport-request-${b.id}'),
            child: Row(children: [
              Expanded(
                child:
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.title, style: context.type.titleSmall),
                  const SizedBox(height: 3),
                  Text(b.whenLabel, style: context.type.bodySmall),
                ]),
              ),
              StatusChip(b.status.label, tone: ChipTone.neutral, height: 24),
            ]),
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          key: const ValueKey('passport-view-bookings'),
          onPressed: () => context.go('/bookings'),
          child: Text(t.passportRequestsViewAll),
        ),
      ],
    ]);
  }
}
