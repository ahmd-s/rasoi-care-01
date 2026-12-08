import 'package:flutter/material.dart';

import '../../core/theme/care_plus_theme.dart';
import '../../core/widgets/care_widgets.dart';
import '../../l10n/l10n_extensions.dart';

/// Who is signed in: the technician's real name and their Rasoi Care
/// technician ID (the partner code the owner's acceptance issues). Both come
/// from the server's technician record — nothing is invented, so a missing
/// name or an ID not yet issued is said plainly instead of filled in.
class TechnicianIdentityCard extends StatelessWidget {
  const TechnicianIdentityCard({super.key, required this.name, required this.partnerCode});
  final String? name;
  final String? partnerCode;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final hasName = name != null && name!.trim().isNotEmpty;
    final hasCode = partnerCode != null && partnerCode!.trim().isNotEmpty;
    return CareCard(
      key: const Key('technician-identity-card'),
      child: Row(children: [
        Blob(hasName ? _initials(name!) : '?', size: 44),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hasName ? name!.trim() : t.identityNameMissing,
                key: const Key('technician-identity-name'),
                style: context.type.titleSmall),
            const SizedBox(height: 4),
            Text(
              hasCode ? t.identityTechnicianId(partnerCode!.trim()) : t.identityIdPending,
              key: const Key('technician-identity-id'),
              style: hasCode
                  ? CareType.mono(context.scheme.onSurface, size: 12.5, w: FontWeight.w600)
                  : context.type.bodySmall,
            ),
          ]),
        ),
      ]),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }
}
