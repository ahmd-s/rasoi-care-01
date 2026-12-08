import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'month_report.dart';

/// Money tab (carepoint-preview): this month's estimated payout, how it is
/// made up, and commission per completed job.
class TechMoneyScreen extends StatelessWidget {
  const TechMoneyScreen({super.key, this.previewReport});

  /// For screenshot tests: show this report instead of loading.
  final Map<String, dynamic>? previewReport;

  @override
  Widget build(BuildContext context) => MonthReportView(
        previewReport: previewReport,
        title: 'Money',
        subtitle: 'Monthly earnings and payment slips.',
        builder: (context, r) {
          final rate = ((r['commissionRate'] as num?) ?? 0) * 100;
          final payroll = r['employmentType'] == 'payroll';
          final jobs = (r['jobs'] as List).cast<Map<String, dynamic>>();
          final salary = r['basicSalaryPaise'] as num?;
          final petrol = r['petrolAllowancePaise'] as num?;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const Key('estimated-payout'),
                padding: const EdgeInsets.all(18),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Estimated payout',
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
                  const SizedBox(height: 6),
                  Text(
                      r['salaryPending'] == true
                          ? 'Salary pending'
                          : rupees(r['estimatedPayoutPaise'] as num),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontSize: 28,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                      '${payroll ? 'Salary + commission' : 'Commission'} · ${rate.toStringAsFixed(0)}% commission',
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
                ]),
              ),
              ReportPanel(title: 'Payout breakdown', children: [
                ReportRow('Job commission', rupees(r['commissionTotalPaise'] as num)),
                if (payroll)
                  ReportRow('Base salary', salary == null ? 'Awaiting setup' : rupees(salary)),
                if (payroll && petrol != null) ReportRow('Petrol allowance', rupees(petrol)),
                ReportRow('Penalties recorded', rupees((r['penaltiesPaise'] as num).abs())),
                ReportRow('Incentives', rupees(r['incentivesPaise'] as num)),
                ReportRow('Payout account',
                    r['payoutAccountLast4'] == null ? 'Not added' : 'Ending ${r['payoutAccountLast4']}'),
                const SizedBox(height: 8),
                Text(
                    'Commission uses completed service charges before GST and fees. '
                    'Itemised spare parts are excluded.',
                    style: Theme.of(context).textTheme.bodySmall),
                if (r['payoutSlip'] == null) ...[
                  const SizedBox(height: 4),
                  Text(
                      'The payment slip is available after the month closes and the admin '
                      'records the payout.',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ]),
              if (r['payoutSlip'] is Map)
                ReportPanel(title: 'Payment slip', children: [
                  ReportRow('Amount paid',
                      rupees((r['payoutSlip'] as Map)['amountPaise'] as num), bold: true),
                  if ((r['payoutSlip'] as Map)['reference'] != null)
                    ReportRow('Reference', '${(r['payoutSlip'] as Map)['reference']}'),
                  ReportRow('Recorded on',
                      shortDate((r['payoutSlip'] as Map)['recordedAt'] as String?)),
                ]),
              ReportPanel(title: 'Job commission', children: [
                if (jobs.isEmpty)
                  const Text('No completed jobs this month.')
                else
                  for (final j in jobs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${j['bookingId']}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${shortDate(j['completedAt'] as String?)} · '
                                'service ${rupees(j['serviceBasePaise'] as num)}',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                        ),
                        Text(rupees(j['commissionPaise'] as num),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
              ]),
              OutlinedButton.icon(
                onPressed: () => context.push('/tech/earnings-history'),
                icon: const Icon(Icons.history),
                label: const Text('Earnings history'),
              ),
            ],
          );
        },
      );
}
