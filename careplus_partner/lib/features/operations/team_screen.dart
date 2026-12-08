import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/care_widgets.dart';
import '../../core/theme/care_plus_theme.dart';
import '../../data/operations/models.dart';
import '../../state/operations_providers.dart';
import '../../state/auth_providers.dart';
import '../apply/vehicle_registration.dart';
import 'dashboard_header.dart';
import 'location_picker.dart';

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(operationsRepositoryProvider);
    final allTeam = repo.team();
    final filter = ref.watch(locationFilterProvider);
    final team = allTeam?.where((t) => filter.matches(t.area)).toList();
    final failed = repo.fetchFailed('technicians');

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DashboardHeader(
              eyebrow: 'Rasoi Care operations',
              title: 'Technician team',
              trailing: LocationPickerChip(),
            ),
            Expanded(
              child: team != null
                  ? _TeamBody(team: team)
                  : failed
                  ? EmptyState(
                      glyph: '⚠',
                      title: "Couldn't load the team",
                      body: 'Check your connection and try again.',
                      action: FilledButton(
                        onPressed: () => repo.retryFetch('technicians'),
                        child: const Text('Retry'),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamBody extends ConsumerWidget {
  const _TeamBody({required this.team});
  final List<AdminTeamMember> team;

  String _dutyLabel(DutyStatus d) => switch (d) {
    DutyStatus.onJob => 'On job',
    DutyStatus.idle => 'Idle',
    DutyStatus.offDuty => 'Off duty',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onDuty = team.where((t) => t.duty != DutyStatus.offDuty).length;
    final pendingReview = team
        .where(
          (t) =>
              t.applicationSubmitted &&
              !t.verified &&
              t.reviewStatus != 'rejected',
        )
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        Row(
          children: [
            Expanded(
              child: _Kpi(label: 'On duty', value: '$onDuty / ${team.length}'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Kpi(
                label: 'Awaiting review',
                value: '$pendingReview',
                warn: pendingReview > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (team.isEmpty)
          const EmptyState(
            glyph: '◌',
            title: 'No technicians yet',
            body:
                'Technicians who sign up in the Partner app will appear here.',
          )
        else
          Stagger(
            children: [
              for (final t in team)
                CareCard(
                  onTap: () => _openDetail(context, ref, t),
                  child: Row(
                    children: [
                      Blob(t.initials, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              t.partnerCode != null
                                  ? '${t.specialties} · ${t.statsLabel} · ${t.partnerCode}'
                                  : '${t.specialties} · ${t.statsLabel}',
                              style: context.type.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _StatusBadge(t),
                          const SizedBox(height: 4),
                          Text(
                            _dutyLabel(t.duty),
                            style: TextStyle(
                              fontSize: 11,
                              color: context.care.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  void _openDetail(BuildContext context, WidgetRef ref, AdminTeamMember t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TechnicianDetailSheet(member: t),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.member);
  final AdminTeamMember member;
  @override
  Widget build(BuildContext context) {
    if (member.verified) {
      return Text(
        '★ ${member.rating}',
        style: CareType.mono(
          context.scheme.secondary,
          size: 12.5,
          w: FontWeight.w600,
        ),
      );
    }
    if (member.reviewStatus == 'rejected') {
      return const StatusChip('Rejected', tone: ChipTone.danger, height: 22);
    }
    return StatusChip(
      member.applicationSubmitted ? 'Awaiting review' : 'Applying',
      tone: ChipTone.warning,
      height: 22,
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, this.warn = false});
  final String label, value;
  final bool warn;
  @override
  Widget build(BuildContext context) => CareCard(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(label),
        const SizedBox(height: 6),
        Text(
          value,
          style: CareType.mono(
            warn ? context.scheme.secondary : context.scheme.onSurface,
            size: 21,
            w: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Full KYC application review — everything TechApplyScreen (careplus_partner)
/// collected: profile photo, category/area, experience, ID documents, bank
/// payout details, vehicle number — plus the Accept / Reject actions once an
/// owner has checked it all. Accepting a payroll technician also sets their
/// basic salary and petrol allowance; nothing is defaulted.
class _TechnicianDetailSheet extends ConsumerStatefulWidget {
  const _TechnicianDetailSheet({required this.member});
  final AdminTeamMember member;
  @override
  ConsumerState<_TechnicianDetailSheet> createState() =>
      _TechnicianDetailSheetState();
}

/// Whole rupees typed by the owner -> paise, or null when it is not a plain
/// non-negative whole number. Exposed for tests.
int? rupeesToPaise(String text) {
  final t = text.trim().replaceAll(',', '');
  if (!RegExp(r'^[0-9]{1,9}$').hasMatch(t)) return null;
  return int.parse(t) * 100;
}

/// The owner-side ceiling the server also enforces (INR 10,00,000), only to
/// catch a stray extra digit.
const maxCompensationPaise = 100000000;

class _TechnicianDetailSheetState
    extends ConsumerState<_TechnicianDetailSheet> {
  bool _busy = false;
  TechnicianEarnings? _earnings;
  bool _loadingEarnings = true;
  final _salaryCtrl = TextEditingController();
  final _petrolCtrl = TextEditingController();
  String? _salaryError;
  String? _petrolError;

  /// An accepted payroll technician's pay is read-only until the owner taps
  /// "Edit pay" (or "Set pay" when it was never recorded).
  bool _editingPay = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(currentRoleProvider) == AdminRole.owner) _loadEarnings();
  }

  @override
  void dispose() {
    _salaryCtrl.dispose();
    _petrolCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEarnings() async {
    final id = widget.member.id;
    if (id == null) {
      setState(() => _loadingEarnings = false);
      return;
    }
    final earnings = await ref
        .read(operationsRepositoryProvider)
        .fetchTechnicianEarnings(id);
    if (!mounted) return;
    setState(() {
      _earnings = earnings;
      _loadingEarnings = false;
    });
  }

  bool get _isOwner => ref.read(currentRoleProvider) == AdminRole.owner;

  /// Why this technician cannot be accepted right now (empty = can be).
  List<String> get _blockers {
    final m = widget.member;
    return [
      if (!m.documentsDeferred && m.missingDocuments.isNotEmpty)
        'Missing required documents: ${m.missingDocuments.join(', ')}.',
      if (m.isPayroll && !m.compensationSupported)
        "This server doesn't support payroll pay yet, so a payroll technician can't be "
            'accepted. Update the server first.',
      if (m.isPayroll && !_isOwner)
        'Only the owner can accept a payroll technician and set their pay.',
    ];
  }

  bool _validateAmounts() {
    final salary = rupeesToPaise(_salaryCtrl.text);
    final petrol = rupeesToPaise(_petrolCtrl.text);
    String? salaryError;
    String? petrolError;
    if (_salaryCtrl.text.trim().isEmpty) {
      salaryError = 'Enter the basic salary.';
    } else if (salary == null) {
      salaryError = 'Use whole rupees only, e.g. 25000.';
    } else if (salary <= 0) {
      salaryError = 'Basic salary must be more than ₹0.';
    } else if (salary > maxCompensationPaise) {
      salaryError = 'That looks too large — check the amount.';
    }
    if (_petrolCtrl.text.trim().isEmpty) {
      petrolError = 'Enter the petrol allowance (enter 0 for none).';
    } else if (petrol == null) {
      petrolError = 'Use whole rupees only, e.g. 1500.';
    } else if (petrol > maxCompensationPaise) {
      petrolError = 'That looks too large — check the amount.';
    }
    setState(() {
      _salaryError = salaryError;
      _petrolError = petrolError;
    });
    return salaryError == null && petrolError == null;
  }

  Future<void> _accept() async {
    final m = widget.member;
    final id = m.id;
    if (id == null || _blockers.isNotEmpty) return;
    int? salaryPaise;
    int? petrolPaise;
    if (m.isPayroll) {
      if (!_validateAmounts()) return;
      salaryPaise = rupeesToPaise(_salaryCtrl.text);
      petrolPaise = rupeesToPaise(_petrolCtrl.text);
    }
    // Irreversible in practice — see verify_technician's own comment
    // ("there's no unverify") — and it puts someone straight into real
    // customer routing, so a single accidental tap while scrolling a
    // review queue shouldn't be enough to do it.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('accept-dialog'),
        title: const Text('Accept this technician?'),
        content: Text(
          'They will immediately start receiving real bookings and appear '
          'as verified in the Partner app. This cannot be undone from here.'
          '${m.isPayroll ? '\n\nBasic salary ${Money.rupees(salaryPaise!)} and petrol allowance ${Money.rupees(petrolPaise!)} will be saved.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('accept-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final result = await ref
        .read(operationsRepositoryProvider)
        .verifyTechnician(
          id,
          basicSalaryPaise: salaryPaise,
          petrolAllowancePaise: petrolPaise,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('${m.name} accepted.')));
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.message ?? 'Could not accept — check connection.',
          ),
        ),
      );
    }
  }

  void _startEditPay() {
    final m = widget.member;
    _salaryCtrl.text = m.basicSalaryPaise == null
        ? ''
        : '${m.basicSalaryPaise! ~/ 100}';
    _petrolCtrl.text = m.petrolAllowancePaise == null
        ? ''
        : '${m.petrolAllowancePaise! ~/ 100}';
    setState(() {
      _salaryError = null;
      _petrolError = null;
      _editingPay = true;
    });
  }

  Future<void> _savePay() async {
    final id = widget.member.id;
    if (id == null || !_validateAmounts()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final result = await ref
        .read(operationsRepositoryProvider)
        .setTechnicianCompensation(
          id,
          basicSalaryPaise: rupeesToPaise(_salaryCtrl.text)!,
          petrolAllowancePaise: rupeesToPaise(_petrolCtrl.text)!,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text("${widget.member.name}'s pay was saved.")),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.message ?? 'Could not save the pay — check connection.',
          ),
        ),
      );
    }
  }

  Future<void> _reject() async {
    final id = widget.member.id;
    if (id == null) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => const _RejectDialog(),
    );
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final result = await ref
        .read(operationsRepositoryProvider)
        .rejectTechnician(id, reason);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text("${widget.member.name}'s application was rejected."),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.message ?? 'Could not reject — check connection.',
          ),
        ),
      );
    }
  }

  String get _reviewLabel {
    final m = widget.member;
    return switch (m.reviewStatus) {
      'verified' => 'Accepted',
      'rejected' => 'Rejected',
      'draft' => 'Application not submitted yet',
      'pending' => 'Awaiting your review',
      _ =>
        m.verified
            ? 'Accepted'
            : (m.applicationSubmitted ? 'Awaiting your review' : '—'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.member;
    final isOwner = ref.watch(currentRoleProvider) == AdminRole.owner;
    final blockers = _blockers;
    final canReview = t.id != null && !t.verified;
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: ListView(
          controller: scrollController,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: context.care.hairline,
                  borderRadius: Radii.pill,
                ),
              ),
            ),
            Row(
              children: [
                t.photoUrl != null
                    ? CircleAvatar(
                        radius: 28,
                        backgroundImage: NetworkImage(t.photoUrl!),
                      )
                    : Blob(t.initials, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(t.specialties, style: context.type.bodySmall),
                    ],
                  ),
                ),
                _StatusBadge(t),
              ],
            ),
            const Divider(height: 30),
            _row(context, 'Review status', _reviewLabel),
            if (t.reviewStatus == 'rejected' &&
                (t.rejectionReason ?? '').isNotEmpty)
              _row(context, 'Rejection reason', t.rejectionReason!),
            _row(
              context,
              'Service area',
              t.area?.isNotEmpty == true ? t.area! : '—',
            ),
            _row(
              context,
              'Experience',
              t.experienceYears != null ? '${t.experienceYears} years' : '—',
            ),
            _row(context, 'Rating', '★ ${t.rating}'),
            _row(context, 'Jobs completed', t.statsLabel),
            if (isOwner && t.locationComplianceSupported) ...[
              _row(
                context,
                'Location interruptions this month',
                '${t.locationIssuesThisMonth}',
              ),
              if (t.fineEligibleThisMonth)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: StatusChip(
                    'Fine eligible — owner review required',
                    tone: ChipTone.warning,
                    height: 24,
                  ),
                ),
            ],
            _row(context, 'Employment type', switch (t.employmentType) {
              'payroll' => 'Payroll',
              'outsourced' => 'Outsourced / independent',
              _ => '—',
            }),
            // Safety / traffic-compliance detail the technician entered.
            _row(
              context,
              'Vehicle number',
              t.vehicleRegistration?.isNotEmpty == true
                  ? formatVehicleRegistration(t.vehicleRegistration!)
                  : 'Not provided',
            ),
            if (isOwner && t.isPayroll) ...[
              const SizedBox(height: 10),
              const Eyebrow('Payroll pay'),
              const SizedBox(height: 8),
              if (t.verified && !_editingPay) ...[
                _row(
                  context,
                  'Basic salary',
                  t.basicSalaryPaise != null
                      ? Money.rupees(t.basicSalaryPaise!)
                      : 'Not set',
                ),
                _row(
                  context,
                  'Petrol allowance',
                  t.petrolAllowancePaise != null
                      ? Money.rupees(t.petrolAllowancePaise!)
                      : 'Not set',
                ),
                if (t.compensationSupported)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      key: const Key('edit-pay-button'),
                      onPressed: _busy ? null : _startEditPay,
                      child: Text(
                        t.basicSalaryPaise == null &&
                                t.petrolAllowancePaise == null
                            ? 'Set pay'
                            : 'Edit pay',
                      ),
                    ),
                  ),
              ] else ...[
                CareField(
                  'Basic salary (₹)',
                  key: const Key('basic-salary-field'),
                  controller: _salaryCtrl,
                  keyboardType: TextInputType.number,
                ),
                if (_salaryError != null) _fieldError(context, _salaryError!),
                const SizedBox(height: 10),
                CareField(
                  'Petrol allowance (₹)',
                  key: const Key('petrol-allowance-field'),
                  controller: _petrolCtrl,
                  keyboardType: TextInputType.number,
                ),
                if (_petrolError != null) _fieldError(context, _petrolError!),
                const SizedBox(height: 6),
                if (t.verified) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('cancel-pay-button'),
                          onPressed: _busy
                              ? null
                              : () => setState(() => _editingPay = false),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          key: const Key('save-pay-button'),
                          onPressed: _busy ? null : _savePay,
                          child: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Save pay'),
                        ),
                      ),
                    ],
                  ),
                ] else
                  Text(
                    'You set these when you accept. The technician sees them in their profile.',
                    style: context.type.bodySmall,
                  ),
              ],
            ],
            if (isOwner) ...[
              const SizedBox(height: 10),
              const Eyebrow('Earnings'),
              const SizedBox(height: 8),
              if (_loadingEarnings)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_earnings == null)
                Text(
                  'Could not load earnings — check connection.',
                  style: context.type.bodySmall,
                )
              else ...[
                _row(
                  context,
                  'Commission rate',
                  '${(_earnings!.commissionRate * 100).round()}%',
                ),
                _row(
                  context,
                  'Total commission',
                  Money.rupees(_earnings!.commissionTotalPaise),
                ),
                _row(
                  context,
                  'Net payout',
                  Money.rupees(_earnings!.netTotalPaise),
                ),
                if (_earnings!.incentives.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Bonus & incentives',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final e in _earnings!.incentives)
                    _ledgerRow(context, e, color: context.care.success),
                ],
                if (_earnings!.fines.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Fines',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final e in _earnings!.fines)
                    _ledgerRow(context, e, color: context.scheme.error),
                ],
              ],
            ],
            const SizedBox(height: 10),
            Eyebrow('Aadhaar card'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _kycDocThumb(
                    context,
                    t.id,
                    'aadhar-front',
                    t.aadharDocumentReady,
                    'Front',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _kycDocThumb(
                    context,
                    t.id,
                    'aadhar-back',
                    t.aadharDocumentBackReady,
                    'Back',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Eyebrow('PAN card'),
            const SizedBox(height: 8),
            _kycDocThumb(context, t.id, 'pan', t.panDocumentReady, 'PAN'),
            // Older technician rows created before Aadhaar/PAN got their own
            // upload fields only ever had this generic one — still shown so
            // nothing on file silently disappears from review.
            if (t.idDocumentUrl != null) ...[
              const SizedBox(height: 18),
              Eyebrow('Other ID document'),
              const SizedBox(height: 8),
              _docThumb(context, t.idDocumentUrl, 'ID'),
            ],
            if (isOwner) ...[
              const SizedBox(height: 18),
              Eyebrow('Payout bank details'),
              const SizedBox(height: 8),
              _row(
                context,
                'Account holder',
                t.bankAccountName?.isNotEmpty == true
                    ? t.bankAccountName!
                    : '—',
              ),
              _row(
                context,
                'Account number',
                t.bankAccountNumber?.isNotEmpty == true
                    ? t.bankAccountNumber!
                    : '—',
              ),
              _row(
                context,
                'IFSC',
                t.bankIfsc?.isNotEmpty == true ? t.bankIfsc! : '—',
              ),
              const SizedBox(height: 8),
              _kycDocThumb(
                context,
                t.id,
                'bank-passbook',
                t.bankPassbookReady,
                'Passbook / cheque',
              ),
            ],
            const SizedBox(height: 20),
            if (canReview) ...[
              if (blockers.isNotEmpty)
                Container(
                  key: const Key('accept-blockers'),
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: Radii.rMd,
                    border: Border.all(
                      color: context.care.warning.withValues(alpha: 0.5),
                    ),
                    color: context.care.warning.withValues(alpha: 0.1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final b in blockers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(b, style: context.type.bodySmall),
                        ),
                    ],
                  ),
                ),
              if (t.documentsDeferred && t.missingDocuments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Staging mode: documents are optional here. Missing: ${t.missingDocuments.join(', ')}.',
                    key: const Key('docs-optional-note'),
                    style: context.type.bodySmall,
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('accept-button'),
                  onPressed: _busy || blockers.isNotEmpty ? null : _accept,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Accept technician'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('reject-button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.scheme.error,
                    side: BorderSide(color: context.scheme.error),
                  ),
                  onPressed: _busy ? null : _reject,
                  child: const Text('Reject application'),
                ),
              ),
            ] else if (t.verified)
              Center(
                child: Text(
                  t.partnerCode != null
                      ? 'Accepted · Partner ID ${t.partnerCode}'
                      : 'Already accepted',
                  style: context.type.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fieldError(BuildContext context, String message) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      message,
      style: context.type.bodySmall!.copyWith(color: context.scheme.error),
    ),
  );

  Widget _docThumb(BuildContext context, String? url, String label) {
    if (url == null) {
      return _missingDoc(context, label);
    }
    return ClipRRect(
      borderRadius: Radii.rMd,
      child: Image.network(
        url,
        height: 140,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _unreadableDoc(context, label),
      ),
    );
  }

  Widget _missingDoc(BuildContext context, String label) => Container(
    key: Key('doc-missing-$label'),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: Radii.rMd,
      border: Border.all(color: context.care.warning.withValues(alpha: 0.4)),
      color: context.care.warning.withValues(alpha: 0.08),
    ),
    child: Row(
      children: [
        Icon(
          Icons.warning_amber_rounded,
          size: 16,
          color: context.care.warning,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label — missing',
            style: context.type.bodySmall!.copyWith(
              color: context.care.warning,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _unreadableDoc(BuildContext context, String label) => Container(
    height: 140,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: Radii.rMd,
      border: Border.all(color: context.scheme.error.withValues(alpha: 0.4)),
    ),
    child: Text(
      "$label — couldn't be loaded",
      style: context.type.bodySmall!.copyWith(color: context.scheme.error),
    ),
  );

  /// A KYC document is fetched through GET /api/technicians/<id>/document/<kind>
  /// with the owner's own bearer token on every request — the technician
  /// listing never hands out the underlying storage URL (see
  /// technician_row_to_dict's redact_documents). Tapping opens it full-screen
  /// so the owner can actually read the card.
  Widget _kycDocThumb(
    BuildContext context,
    String? technicianId,
    String kind,
    bool ready,
    String label,
  ) {
    if (technicianId == null || !ready) return _missingDoc(context, label);
    final repo = ref.read(operationsRepositoryProvider);
    return FutureBuilder<Map<String, String>>(
      future: repo.documentHeaders(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 140,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        return InkWell(
          key: Key('doc-open-$kind'),
          borderRadius: Radii.rMd,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DocumentViewerScreen(
                title: label,
                url: repo.documentUrl(technicianId, kind),
                headers: snapshot.data!,
              ),
            ),
          ),
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: Radii.rMd,
                child: Image.network(
                  repo.documentUrl(technicianId, kind),
                  headers: snapshot.data,
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _unreadableDoc(context, label),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: Radii.pill,
                  ),
                  child: const Icon(
                    Icons.zoom_out_map,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ledgerRow(
    BuildContext context,
    TechnicianLedgerEntry entry, {
    required Color color,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(entry.reason, style: context.type.bodySmall)),
        Text(
          '${entry.amountPaise >= 0 ? '+' : ''}${Money.rupees(entry.amountPaise)}',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: context.type.bodySmall),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

/// Collects the reason an application is rejected (shown to the technician).
class _RejectDialog extends StatefulWidget {
  const _RejectDialog();
  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _controller.text.trim();
    if (reason.length < 3) {
      setState(() => _error = 'Give a short reason (at least 3 characters).');
      return;
    }
    if (reason.length > 300) {
      setState(() => _error = 'Keep the reason under 300 characters.');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('reject-dialog'),
    title: const Text('Reject this application?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'The technician will see your reason and can fix the issue and '
          'submit again.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('reject-reason-field'),
          controller: _controller,
          maxLines: 3,
          maxLength: 300,
          decoration: InputDecoration(labelText: 'Reason', errorText: _error),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('reject-confirm'),
        onPressed: _submit,
        child: const Text('Reject'),
      ),
    ],
  );
}

/// Full-screen, zoomable view of one KYC document, fetched with the owner's
/// bearer token. Nothing here caches or logs the image.
class DocumentViewerScreen extends StatelessWidget {
  const DocumentViewerScreen({
    super.key,
    required this.title,
    required this.url,
    required this.headers,
  });
  final String title;
  final String url;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: InteractiveViewer(
      maxScale: 6,
      child: Center(
        child: Image.network(
          url,
          headers: headers,
          fit: BoxFit.contain,
          loadingBuilder: (_, child, progress) => progress == null
              ? child
              : const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, __, ___) => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              "This document couldn't be loaded right now.",
              key: const Key('document-load-error'),
              style: context.type.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}
