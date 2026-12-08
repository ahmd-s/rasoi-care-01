import 'package:flutter/material.dart';

import '../../core/theme/care_plus_theme.dart';
import '../../core/widgets/care_widgets.dart';
import '../../data/models.dart';
import '../../l10n/l10n_extensions.dart';

/// The fixed pay the owner set when accepting a PAYROLL technician. Amounts
/// come straight from the server (paise); an amount the owner has not set is
/// shown as "Not set yet" — never as ₹0. Outsourced technicians never see
/// this card.
class PayrollPayCard extends StatelessWidget {
  const PayrollPayCard({super.key, required this.basicSalaryPaise, required this.petrolAllowancePaise});
  final int? basicSalaryPaise;
  final int? petrolAllowancePaise;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    Widget row(String label, int? paise, Key key) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: context.type.bodyMedium),
            Text(paise == null ? t.payrollNotSet : Money.rupees(paise),
                key: key,
                style: paise == null
                    ? context.type.bodySmall
                    : CareType.mono(context.scheme.onSurface, size: 14, w: FontWeight.w600)),
          ]),
        );
    return CareCard(
      key: const Key('payroll-pay-card'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(t.payrollPayTitle),
        const SizedBox(height: 8),
        row(t.payrollBasicSalary, basicSalaryPaise, const Key('payroll-basic-salary')),
        row(t.payrollPetrolAllowance, petrolAllowancePaise, const Key('payroll-petrol-allowance')),
        const SizedBox(height: 4),
        Text(t.payrollSetByOwner, style: context.type.bodySmall),
      ]),
    );
  }
}
