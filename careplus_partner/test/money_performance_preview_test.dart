import 'dart:io';
import 'dart:ui' as ui;

import 'package:care_plus_partner/features/earnings/tech_money_screen.dart';
import 'package:care_plus_partner/features/performance/tech_performance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Same shape as app.py technician_month_report.
const _report = {
  'month': '2026-12', 'employmentType': 'payroll', 'commissionRate': 0.1,
  'jobs': [
    {'bookingId': 'RC-42', 'service': 'Mixer Grinder · Repair', 'completedAt': '2026-12-05T10:00:00Z',
     'serviceBasePaise': 34900, 'commissionPaise': 3490, 'rating': 5},
    {'bookingId': 'RC-39', 'service': 'Chimney · Installation', 'completedAt': '2026-12-04T10:00:00Z',
     'serviceBasePaise': 69900, 'commissionPaise': 6990, 'rating': null},
  ],
  'commissionTotalPaise': 10480, 'basicSalaryPaise': null, 'petrolAllowancePaise': null,
  'incentivesPaise': 0, 'penaltiesPaise': 0, 'estimatedPayoutPaise': 10480, 'salaryPending': true,
  'payoutAccountLast4': '4321', 'completedJobs': 2,
  'payoutSlip': {'amountPaise': 1250000, 'reference': 'UTR123', 'recordedAt': '2026-12-31T10:00:00Z'},
  'ratingCounts': {'5': 1, '4': 0, '3': 0, '2': 0, '1': 0}, 'averageRating': 5, 'ratedJobs': 1,
  'appliances': [
    {'appliance': 'Mixer Grinder', 'jobs': 1, 'ratedJobs': 1, 'averageStars': 5.0},
    {'appliance': 'Chimney', 'jobs': 1, 'ratedJobs': 0, 'averageStars': null},
  ],
  'lateArrivals': [], 'lateArrivalGraceMinutes': 60,
  'incentiveMilestones': [
    {'label': '15 jobs in a week', 'bonusPaise': 20000},
    {'label': '75 jobs in a month', 'bonusPaise': 50000},
  ],
};

Future<void> _shot(WidgetTester t, Widget screen, String name) async {
  t.view.physicalSize = const Size(393, 1500);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  const key = Key('shot');
  await t.pumpWidget(ProviderScope(
      child: MaterialApp(home: RepaintBoundary(key: key, child: screen))));
  await t.pumpAndSettle();
  final b = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final bytes = await t.runAsync(() async =>
      (await b.toImage()).toByteData(format: ui.ImageByteFormat.png));
  Directory('build/preview').createSync(recursive: true);
  File('build/preview/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('money tab', (t) async {
    await _shot(t, const TechMoneyScreen(previewReport: _report), 'money_tab');
    expect(find.text('Salary pending'), findsOneWidget);
    expect(find.text('₹104.80'), findsWidgets);
    expect(find.text('Payment slip'), findsOneWidget);
    expect(find.text('UTR123'), findsOneWidget);
  });
  testWidgets('performance tab', (t) async {
    await _shot(t, const TechPerformanceScreen(previewReport: _report), 'performance_tab');
    expect(find.text('Completed jobs'), findsWidgets);
    expect(find.text('Awaiting rating'), findsOneWidget);
  });
}
