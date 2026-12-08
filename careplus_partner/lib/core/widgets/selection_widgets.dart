import 'package:flutter/material.dart';

import '../theme/care_plus_theme.dart';

/// A pill the person toggles on/off (e.g. the trades a technician works in).
///
/// Both states keep strong text contrast so neither looks "disabled":
/// unselected is ink on the card surface with a clearly visible border;
/// selected is the primary-container tint with the on-container text, a
/// thicker primary border and a check mark — so state is never conveyed by
/// colour alone.
class SelectableChip extends StatelessWidget {
  const SelectableChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Colours used for a state, exposed so tests can assert their contrast.
  static ({Color background, Color foreground, Color border}) colorsFor(
    BuildContext context, {
    required bool selected,
  }) {
    final s = context.scheme;
    return selected
        ? (
            background: s.primaryContainer,
            foreground: s.onPrimaryContainer,
            border: s.primary,
          )
        : (
            background: s.surface,
            foreground: s.onSurface,
            border: context.care.inkMuted,
          );
  }

  @override
  Widget build(BuildContext context) {
    final c = colorsFor(context, selected: selected);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: c.background,
        shape: StadiumBorder(
            side: BorderSide(color: c.border, width: selected ? 2 : 1.25)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 18, color: c.foreground),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: c.foreground)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A full-width single-choice card (radio behaviour) used for "how will you
/// work with us". Every option uses the identical layout and type so the
/// choices are equally legible; only the selection state differs.
class OptionCard extends StatelessWidget {
  const OptionCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final bg = selected ? s.primaryContainer : s.surface;
    final fg = selected ? s.onPrimaryContainer : s.onSurface;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: title,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.rMd,
          side: BorderSide(
              color: selected ? s.primary : context.care.inkMuted,
              width: selected ? 2 : 1.25),
        ),
        child: InkWell(
          borderRadius: Radii.rMd,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: selected ? s.primary : context.care.inkMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: fg)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
