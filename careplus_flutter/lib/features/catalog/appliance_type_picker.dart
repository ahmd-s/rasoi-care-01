import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/care_plus_theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';

/// "Which type do you have?" — shown after tapping an appliance category on
/// Home or All services. Shows real product photos of each type; the pick
/// is optional and is passed to the technician in the booking notes.
Future<void> showApplianceTypePicker(
    BuildContext context, WidgetRef ref, Appliance appliance,
    {bool replace = false}) async {
  // A package with no types (the all-appliance check up) goes straight on.
  if (appliance.types.isEmpty) {
    ref.read(selectedApplianceTypeProvider.notifier).state = null;
    context.push('/services/${appliance.name}');
    return;
  }
  final picked = await showDialog<_PickResult>(
    context: context,
    builder: (_) => _ApplianceTypeDialog(appliance: appliance),
  );
  if (picked == null || !context.mounted) return;
  ref.read(selectedApplianceTypeProvider.notifier).state = picked.type;
  // "Change type" on the service screen only swaps the type in place.
  if (!replace) context.push('/services/${appliance.name}');
}

class _PickResult {
  const _PickResult(this.type);
  final String? type;
}

class _ApplianceTypeDialog extends StatefulWidget {
  const _ApplianceTypeDialog({required this.appliance});
  final Appliance appliance;
  @override
  State<_ApplianceTypeDialog> createState() => _ApplianceTypeDialogState();
}

class _ApplianceTypeDialogState extends State<_ApplianceTypeDialog> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    final types = widget.appliance.types;
    // Only one kind exists — nothing to choose, so it's pre-selected.
    if (types.length == 1) _selected = types.single.id;
  }

  @override
  Widget build(BuildContext context) {
    final types = widget.appliance.types;
    final scheme = Theme.of(context).colorScheme;
    final maxH = MediaQuery.of(context).size.height * 0.8;
    return Dialog(
      key: const Key('appliance-type-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: scheme.surface,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH, maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_title(widget.appliance),
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('Select the type that matches your appliance.',
                            style: TextStyle(
                                fontSize: 14, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Which type do you have?',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 14),
                    LayoutBuilder(builder: (context, c) {
                      const gap = 10.0;
                      final cols = types.length == 1 ? 2 : 3;
                      final w = (c.maxWidth - gap * (cols - 1)) / cols;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final t in types)
                            SizedBox(
                              width: w,
                              child: _TypeCard(
                                type: t,
                                selected: _selected == t.id,
                                onTap: () => setState(() => _selected = t.id),
                              ),
                            ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    key: const Key('see-services'),
                    onPressed: _selected == null
                        ? null
                        : () => Navigator.of(context).pop(_PickResult(_selected)),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('See services'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _title(Appliance a) => a.label;
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.type, required this.selected, required this.onTap});
  final ApplianceType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: type.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.rMd,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            color: scheme.surface,
            border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    color: const Color(0xFFEDEDE8),
                    child: Image.asset(type.asset, fit: BoxFit.cover),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                          color: selected ? scheme.primary : Colors.grey.shade400,
                          width: 2),
                    ),
                    child: selected
                        ? Center(
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle, color: scheme.primary),
                            ),
                          )
                        : null,
                  ),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 9, 9, 11),
                child: Text(type.label,
                    maxLines: 2,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, height: 1.2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
