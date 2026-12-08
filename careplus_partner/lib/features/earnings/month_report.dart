import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/api/api_repository.dart';
import '../../state/providers.dart';

/// Shared bits of the Money and Performance tabs (carepoint-preview): a
/// month picker and the report loaded from /api/technician/report.

String monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);

String rupees(num paise) {
  final r = paise / 100;
  return '₹${NumberFormat('#,##0.00', 'en_IN').format(r)}';
}

String shortDate(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  return d == null ? '—' : DateFormat('d MMM yyyy').format(d);
}

/// Loads the report for a month and rebuilds [builder] with it.
class MonthReportView extends ConsumerStatefulWidget {
  const MonthReportView(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.builder,
      this.previewReport});
  final String title;
  final String subtitle;
  final Widget Function(BuildContext context, Map<String, dynamic> report) builder;

  /// Shows this report instead of loading one — for screenshot tests only.
  final Map<String, dynamic>? previewReport;
  @override
  ConsumerState<MonthReportView> createState() => _MonthReportViewState();
}

class _MonthReportViewState extends ConsumerState<MonthReportView> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _report;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.previewReport != null) {
      setState(() {
        _report = widget.previewReport;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    final repo = ref.read(repositoryProvider);
    final r = repo is ApiRepository ? await repo.fetchMonthReport(monthKey(_month)) : null;
    if (!mounted) return;
    setState(() {
      _report = r;
      _loading = false;
      _failed = r == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final months = [
      for (var i = 0; i < 6; i++) DateTime(DateTime.now().year, DateTime.now().month - i),
    ];
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              Text(widget.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(widget.subtitle, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 14),
              DropdownButtonFormField<DateTime>(
                key: const Key('month-picker'),
                initialValue: _month,
                decoration: const InputDecoration(labelText: 'Month'),
                items: [
                  for (final m in months)
                    DropdownMenuItem(value: m, child: Text(DateFormat('MMMM yyyy').format(m))),
                ],
                onChanged: (m) {
                  if (m == null) return;
                  _month = m;
                  _load();
                },
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_failed)
                Center(
                  child: TextButton(
                    onPressed: _load,
                    child: const Text('Couldn’t load this month. Tap to retry.'),
                  ),
                )
              else
                widget.builder(context, _report!),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded white panel with an optional heading.
class ReportPanel extends StatelessWidget {
  const ReportPanel({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(title!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
            ],
            ...children,
          ],
        ),
      );
}

class ReportRow extends StatelessWidget {
  const ReportRow(this.label, this.value, {super.key, this.bold = false});
  final String label;
  final String value;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w600)),
        ]),
      );
}

/// Big number with a caption, for the summary tiles.
class StatTile extends StatelessWidget {
  const StatTile(this.label, this.value, {super.key});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        ]),
      );
}
