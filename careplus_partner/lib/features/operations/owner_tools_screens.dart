import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/operations/owner_tools_api.dart';

/// Owner tools (carepoint-preview admin): service prices, technician
/// payouts, escalations and live journeys.

String _rs(num paise) => '₹${NumberFormat('#,##0.##', 'en_IN').format(paise / 100)}';

String _when(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  return d == null ? '—' : DateFormat('d MMM, h:mm a').format(d);
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Loads [load] and shows [build] with the result, with pull-to-refresh,
/// a spinner and a retry on failure.
class _Loader<T> extends StatefulWidget {
  const _Loader({super.key, required this.load, required this.build});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) build;
  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant _Loader<T> old) {
    super.didUpdateWidget(old);
    if (old.key != widget.key) _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } on OwnerToolsError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _reload, child: const Text('Retry')),
          ]),
        ),
      );
    }
    return RefreshIndicator(onRefresh: _reload, child: widget.build(context, _data as T, _reload));
  }
}

/// Entry card on the Overview screen.
class OwnerToolsCard extends StatelessWidget {
  const OwnerToolsCard({super.key});
  @override
  Widget build(BuildContext context) => Card(
        key: const Key('owner-tools-card'),
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(children: [
          for (final (icon, label, path) in [
            (Icons.sell_outlined, 'Service prices', '/ops/tools/prices'),
            (Icons.payments_outlined, 'Technician payouts', '/ops/tools/payouts'),
            (Icons.flag_outlined, 'Escalations', '/ops/tools/escalations'),
            (Icons.route_outlined, 'Live journeys', '/ops/tools/live'),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(path),
            ),
        ]),
      );
}

// ------------------------------------------------------------- prices
class ServicePricesScreen extends StatelessWidget {
  const ServicePricesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Service prices')),
        body: _Loader<List<Map<String, dynamic>>>(
          load: OwnerToolsApi.catalog,
          build: (context, rows, reload) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Prices are before platform fee and GST. Changes apply to new '
                    'bookings straight away, and the Customer app shows them next time it opens.'),
              ),
              for (final r in rows)
                Card(
                  child: ListTile(
                    title: Text('${r['appliance']} · ${r['name']}'),
                    subtitle: Text(_summary(r)),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () async {
                      final saved = await showDialog<bool>(
                          context: context, builder: (_) => _PriceDialog(service: r));
                      if (saved == true) reload();
                    },
                  ),
                ),
            ],
          ),
        ),
      );

  static String _summary(Map<String, dynamic> r) {
    final base = r['price'] == 0 ? 'Quote based' : '₹${r['price']}';
    final vp = (r['variantPrices'] as Map).cast<String, dynamic>();
    final types = (r['types'] as List).cast<Map<String, dynamic>>();
    if (vp.isEmpty) return '$base for every type';
    final parts = [
      for (final t in types)
        if (vp[t['id']] != null) '${t['label']} ₹${vp[t['id']]}',
    ];
    return 'Base $base · ${parts.join(' · ')}';
  }
}

class _PriceDialog extends StatefulWidget {
  const _PriceDialog({required this.service});
  final Map<String, dynamic> service;
  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  late final _base = TextEditingController(text: '${widget.service['price']}');
  late final List<Map<String, dynamic>> _types =
      (widget.service['types'] as List).cast<Map<String, dynamic>>();
  late final Map<String, dynamic> _vp = (widget.service['variantPrices'] as Map).cast<String, dynamic>();
  late final Map<String, TextEditingController> _ctrls = {
    for (final t in _types)
      t['id'] as String: TextEditingController(text: _vp[t['id']] == null ? '' : '${_vp[t['id']]}'),
  };
  bool _saving = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('${widget.service['appliance']} · ${widget.service['name']}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const Key('base-price'),
              controller: _base,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Base price (₹)'),
            ),
            if (_types.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Price for a specific type (leave empty to use the base price)'),
              ),
              for (final t in _types)
                TextField(
                  controller: _ctrls[t['id']],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: '${t['label']} (₹)'),
                ),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      );

  Future<void> _save() async {
    final base = int.tryParse(_base.text.trim());
    if (base == null || base < 0) {
      _snack(context, 'Enter the base price in whole rupees.');
      return;
    }
    final variants = <String, int?>{};
    for (final e in _ctrls.entries) {
      final txt = e.value.text.trim();
      final v = txt.isEmpty ? null : int.tryParse(txt);
      if (txt.isNotEmpty && (v == null || v < 0)) {
        _snack(context, 'Type prices must be whole rupees.');
        return;
      }
      if (v != _vp[e.key]) variants[e.key] = v;
    }
    setState(() => _saving = true);
    try {
      await OwnerToolsApi.updatePrices(widget.service['id'] as String,
          price: base, variantPrices: variants);
      if (mounted) Navigator.pop(context, true);
    } on OwnerToolsError catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(context, e.message);
      }
    }
  }
}

// ------------------------------------------------------------- payouts
class PayoutsScreen extends StatefulWidget {
  const PayoutsScreen({super.key});
  @override
  State<PayoutsScreen> createState() => _PayoutsScreenState();
}

class _PayoutsScreenState extends State<PayoutsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String get _key => DateFormat('yyyy-MM').format(_month);

  @override
  Widget build(BuildContext context) {
    final months = [for (var i = 0; i < 6; i++) DateTime(DateTime.now().year, DateTime.now().month - i)];
    return Scaffold(
      appBar: AppBar(title: const Text('Technician payouts')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: DropdownButtonFormField<DateTime>(
            initialValue: _month,
            decoration: const InputDecoration(labelText: 'Month'),
            items: [
              for (final m in months)
                DropdownMenuItem(value: m, child: Text(DateFormat('MMMM yyyy').format(m))),
            ],
            onChanged: (m) => setState(() => _month = m ?? _month),
          ),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey(_key),
            load: () => OwnerToolsApi.payouts(_key),
            build: (context, rows, reload) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                if (rows.isEmpty) const Text('No verified technicians yet.'),
                for (final r in rows)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['name']}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        Text('${r['employmentType'] == 'payroll' ? 'Payroll' : 'Outsourced'} · '
                            '${r['completedJobs']} jobs · rating '
                            '${r['averageRating'] == null ? '—' : '${r['averageRating']} ★'}'),
                        const SizedBox(height: 6),
                        Text('Commission ${_rs(r['commissionTotalPaise'] as num)} · '
                            'incentives ${_rs(r['incentivesPaise'] as num)} · '
                            'penalties ${_rs((r['penaltiesPaise'] as num).abs())}'),
                        Text(
                            r['salaryPending'] == true
                                ? 'Estimated payout: salary not set'
                                : 'Estimated payout: ${_rs(r['estimatedPayoutPaise'] as num)}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        if (r['payoutSlip'] != null)
                          Text('Paid ${_rs((r['payoutSlip'] as Map)['amountPaise'] as num)}'
                              '${(r['payoutSlip'] as Map)['reference'] == null ? '' : ' · ref ${(r['payoutSlip'] as Map)['reference']}'}'
                              ' · ${_when((r['payoutSlip'] as Map)['recordedAt'] as String?)}'),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => _PayoutDialog(row: r, month: _key));
                              if (ok == true) reload();
                            },
                            child: Text(r['payoutSlip'] == null ? 'Record payout' : 'Update payout'),
                          ),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _PayoutDialog extends StatefulWidget {
  const _PayoutDialog({required this.row, required this.month});
  final Map<String, dynamic> row;
  final String month;
  @override
  State<_PayoutDialog> createState() => _PayoutDialogState();
}

class _PayoutDialogState extends State<_PayoutDialog> {
  late final _amount = TextEditingController(
      text: ((widget.row['estimatedPayoutPaise'] as num) / 100).toStringAsFixed(0));
  final _ref = TextEditingController();
  bool _saving = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Payout · ${widget.row['name']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Amount paid (₹)'),
          ),
          TextField(
            controller: _ref,
            decoration: const InputDecoration(labelText: 'Bank / UPI reference (optional)'),
          ),
          const SizedBox(height: 8),
          const Text('This makes the payment slip visible in the technician’s Money tab.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    final rupees = int.tryParse(_amount.text.trim());
                    if (rupees == null || rupees < 0) {
                      _snack(context, 'Enter the amount in whole rupees.');
                      return;
                    }
                    setState(() => _saving = true);
                    try {
                      await OwnerToolsApi.recordPayout(widget.row['technicianId'] as String,
                          month: widget.month,
                          amountPaise: rupees * 100,
                          reference: _ref.text.trim().isEmpty ? null : _ref.text.trim());
                      if (context.mounted) Navigator.pop(context, true);
                    } on OwnerToolsError catch (e) {
                      if (context.mounted) {
                        setState(() => _saving = false);
                        _snack(context, e.message);
                      }
                    }
                  },
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      );
}

// ------------------------------------------------------------- escalations
class EscalationsScreen extends StatelessWidget {
  const EscalationsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Escalations')),
        body: _Loader<List<Map<String, dynamic>>>(
          load: OwnerToolsApi.escalations,
          build: (context, rows, reload) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No open escalations.', textAlign: TextAlign.center),
                ),
              for (final r in rows)
                Card(
                  child: ListTile(
                    title: Text('${r['reason']}'),
                    subtitle: Text('${r['bookingId']} · ${r['service'] ?? ''}\n'
                        '${r['customerName'] ?? ''} · ${_when(r['createdAt'] as String?)}'),
                    isThreeLine: true,
                    trailing: TextButton(
                      onPressed: () async {
                        try {
                          await OwnerToolsApi.resolveEscalation(r['id'] as String);
                          reload();
                        } on OwnerToolsError catch (e) {
                          if (context.mounted) _snack(context, e.message);
                        }
                      },
                      child: const Text('Resolve'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

// ------------------------------------------------------------- live journeys
class LiveJourneysScreen extends StatelessWidget {
  const LiveJourneysScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Live journeys')),
        body: _Loader<List<Map<String, dynamic>>>(
          load: OwnerToolsApi.liveJourneys,
          build: (context, rows, reload) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No technician is on a job right now.', textAlign: TextAlign.center),
                ),
              for (final r in rows)
                Card(
                  child: ListTile(
                    title: Text('${r['technicianName']} · ${r['status']}'),
                    subtitle: Text('${r['bookingId']} · ${r['service']}\n'
                        '${r['customerName'] ?? ''}, ${r['area'] ?? ''} · '
                        'location ${r['lat'] == null ? 'not shared yet' : _when(r['locationAt'] as String?)}'),
                    isThreeLine: true,
                    trailing: r['lat'] == null
                        ? null
                        : IconButton(
                            tooltip: 'Open in Maps',
                            icon: const Icon(Icons.map_outlined),
                            onPressed: () => launchUrl(
                                Uri.parse('https://www.google.com/maps?q=${r['lat']},${r['lng']}'),
                                mode: LaunchMode.externalApplication),
                          ),
                  ),
                ),
            ],
          ),
        ),
      );
}
