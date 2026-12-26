import 'package:flutter/material.dart';

/// A single-line monetary amount that scales down to fit instead of wrapping.
///
/// Prevents the Cashflow "Remaining" hero amount (and every other amount in
/// FinTrack) from wrapping onto a second line and colliding with badges.
class FittedAmountText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Alignment? alignment;

  const FittedAmountText(this.text, {super.key, this.style, this.alignment});

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment ?? Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: style,
      ),
    );
  }
}

/// Formats a non-negative integer string using Indian digit grouping.
/// Example: '101600' -> '1,01,600', '12345678' -> '1,23,45,678'.
String _formatIndianDigits(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) {
    groups.insert(0, rest);
  }
  return '${groups.join(',')},$last3';
}

/// Crisp Indian Rupee formatting without adding extra packages.
///
/// Examples:
///   101600   -> ₹1,01,600.00
///   -1250    -> -₹1,250.00
///   0        -> ₹0.00
///   1500 (fractionDigits: 0) -> ₹1,500
String inr(double amount, {int fractionDigits = 2}) {
  final safeDigits = fractionDigits.clamp(0, 6).toInt();
  final fixed = amount.abs().toStringAsFixed(safeDigits);
  final isZero = !RegExp(r'[1-9]').hasMatch(fixed);
  final negative = amount < 0 && !isZero;

  final dotIndex = fixed.indexOf('.');
  final intPart = dotIndex == -1 ? fixed : fixed.substring(0, dotIndex);
  final fracPart = dotIndex == -1 ? '' : fixed.substring(dotIndex + 1);

  final grouped = _formatIndianDigits(intPart);
  final prefix = negative ? '-₹' : '₹';
  if (safeDigits == 0 || fracPart.isEmpty) {
    return '$prefix$grouped';
  }
  return '$prefix$grouped.$fracPart';
}
