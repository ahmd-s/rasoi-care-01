import 'package:flutter/material.dart';

import '../earnings/month_report.dart';

/// Performance tab (carepoint-preview): completed jobs, incentives,
/// late-arrival reviews and customer ratings for a month.
class TechPerformanceScreen extends StatelessWidget {
  const TechPerformanceScreen({super.key, this.previewReport});

  /// For screenshot tests: show this report instead of loading.
  final Map<String, dynamic>? previewReport;

  @override
  Widget build(BuildContext context) => MonthReportView(
        previewReport: previewReport,
        title: 'Monthly performance',
        subtitle: 'Completed jobs, incentive milestones, arrival reviews and customer ratings.',
        builder: (context, r) {
          final jobs = (r['jobs'] as List).cast<Map<String, dynamic>>();
          final late = (r['lateArrivals'] as List).cast<Map<String, dynamic>>();
          final milestones = (r['incentiveMilestones'] as List).cast<Map<String, dynamic>>();
          final counts = (r['ratingCounts'] as Map).cast<String, dynamic>();
          final appliances = (r['appliances'] as List).cast<Map<String, dynamic>>();
          final avg = r['averageRating'] as num?;
          final small = Theme.of(context).textTheme.bodySmall;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
                children: [
                  StatTile('Completed jobs', '${r['completedJobs']}'),
                  StatTile('Incentive credited', rupees(r['incentivesPaise'] as num)),
                  StatTile('Penalties applied', rupees((r['penaltiesPaise'] as num).abs())),
                  StatTile('Average rating', avg == null ? '—' : '${avg.toStringAsFixed(1)} ★'),
                ],
              ),
              const SizedBox(height: 14),
              ReportPanel(title: 'Monthly incentives', children: [
                for (final m in milestones)
                  ReportRow('${m['label']}', rupees(m['bonusPaise'] as num)),
              ]),
              ReportPanel(title: 'Completed jobs', children: [
                if (jobs.isEmpty)
                  const Text('No completed jobs this month.')
                else
                  for (final j in jobs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${j['bookingId']} · ${j['service']}',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(shortDate(j['completedAt'] as String?), style: small),
                          ]),
                        ),
                        Text(j['rating'] == null ? 'Awaiting rating' : '${j['rating']} ★'),
                      ]),
                    ),
              ]),
              ReportPanel(title: 'Arrival penalties', children: [
                Text(
                    'Arrivals more than ${r['lateArrivalGraceMinutes']} minutes after the '
                    'scheduled time go to review.',
                    style: small),
                const SizedBox(height: 8),
                if (late.isEmpty)
                  const Text('There are no late-arrival reviews for this month.')
                else
                  for (final l in late)
                    ReportRow('${l['bookingId'] ?? ''} · ${shortDate(l['createdAt'] as String?)}',
                        rupees((l['amountPaise'] as num).abs())),
              ]),
              ReportPanel(title: 'Customer ratings', children: [
                Text(avg == null ? '—' : avg.toStringAsFixed(1),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                Text('Average stars · ${r['ratedJobs']} rated jobs', style: small),
                const SizedBox(height: 8),
                for (final star in ['5', '4', '3', '2', '1'])
                  ReportRow('$star ★', '${counts[star] ?? 0}'),
                if (appliances.isNotEmpty) ...[
                  const Divider(height: 24),
                  for (final a in appliances)
                    ReportRow(
                        '${a['appliance']} · ${a['jobs']} jobs, ${a['ratedJobs']} rated',
                        a['averageStars'] == null ? '—' : '${a['averageStars']} ★'),
                ],
              ]),
            ],
          );
        },
      );
}
