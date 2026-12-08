import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/care_widgets.dart';
import '../../l10n/l10n_extensions.dart';
import '../../state/auth_providers.dart';
import '../../state/providers.dart';

/// Shown once the application's submitted but an admin hasn't verified the
/// technician yet — mirrors Urban Company's "we're reviewing your profile"
/// hold state. Nothing to do here but wait (or check again).
class TechPendingScreen extends ConsumerStatefulWidget {
  const TechPendingScreen({super.key});
  @override
  ConsumerState<TechPendingScreen> createState() => _TechPendingScreenState();
}

class _TechPendingScreenState extends ConsumerState<TechPendingScreen> {
  bool _checking = false;

  Future<void> _checkStatus() async {
    setState(() => _checking = true);
    final tech = await fetchTechnicianMe();
    if (!mounted) return;
    // Keep the shared record current so a rejection (and its reason) shows.
    if (tech != null) ref.read(technicianMeProvider.notifier).state = tech;
    setState(() => _checking = false);
    final stage = stageFromTechnicianJson(tech);
    if (stage == TechnicianStage.jobs) {
      routeToStage(context, ref, stage);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.pendingStillReview)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final me = ref.watch(technicianMeProvider);
    if (me?['reviewStatus'] == 'rejected') return _buildRejected(context, me!);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CareDial(
                  value: 0.5,
                  size: 90,
                  stroke: 8,
                  child: Icon(Icons.hourglass_top, color: context.scheme.primary, size: 32),
                ),
                const SizedBox(height: 22),
                Text(t.pendingTitle, style: context.type.headlineMedium),
                const SizedBox(height: 10),
                Text(t.pendingBody,
                    textAlign: TextAlign.center,
                    style: context.type.bodyMedium),
                const SizedBox(height: 26),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StepDot(
                        TimelineStepView(t.pendingStep1Title,
                            t.pendingStep1Detail, TrackState.done),
                      ),
                      StepDot(
                        TimelineStepView(t.pendingStep2Title,
                            t.pendingStep2Detail, TrackState.now),
                      ),
                      StepDot(
                        TimelineStepView(t.pendingStep3Title,
                            t.pendingStep3Detail, TrackState.upcoming),
                        last: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _checking ? null : _checkStatus,
                    child: _checking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(t.pendingCheckStatus),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () async {
                    await ref.read(authServiceProvider).signOut();
                    ref.read(authFlowProvider.notifier).reset();
                    ref.invalidate(repositoryProvider);
                    ref.invalidate(technicianMeProvider);
                    if (context.mounted) context.go('/login');
                  },
                  child: Text(t.commonSignOut),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The owner/staff rejected the application: say so, show their reason and
  /// let the technician fix it and submit again.
  Widget _buildRejected(BuildContext context, Map<String, dynamic> me) {
    final t = context.l10n;
    final reason = (me['rejectionReason'] as String?)?.trim() ?? '';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.report_gmailerrorred_outlined,
                    key: const Key('application-rejected'),
                    color: context.scheme.error,
                    size: 56),
                const SizedBox(height: 18),
                Text(t.pendingRejectedTitle,
                    textAlign: TextAlign.center, style: context.type.headlineMedium),
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  CareCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Eyebrow(t.pendingRejectedReasonLabel),
                      const SizedBox(height: 6),
                      Text(reason,
                          key: const Key('rejection-reason'), style: context.type.bodyMedium),
                    ]),
                  ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('edit-and-resubmit'),
                    onPressed: () => context.push('/tech/apply', extra: me),
                    child: Text(t.pendingRejectedAction),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _checking ? null : _checkStatus,
                  child: Text(t.pendingCheckStatus),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
