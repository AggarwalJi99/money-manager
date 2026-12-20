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

/// Crisp Indian Rupee formatting without adding extra packages.
///
/// Examples:
///   101600   -> ₹1,01,600.00
///   -1250    -> -₹1,250.00
///   0        -> ₹0.00
String inr(double amount, {int fractionDigits = 2}) {
  final negative = amount < 0;
  final absValue = amount.abs();

  // Split into rupees and paise.
  final rupees = absValue.truncate();
  final paise = ((absValue - rupees) * 100).round();

  String formatIndian(int n) {
    if (n == 0) return '0';
    final s = n.toString();
    final buffer = StringBuffer();
    // Indian grouping: rightmost 3 digits, then groups of 2.
    var i = s.length;
    var first = true;
    while (i > 0) {
      final take = first ? (i > 3 ? 3 : i) : 2;
      if (i - take < 0) break;
      final part = s.substring(i - take, i);
      if (!first) buffer.write(',');
      buffer.write(part);
      first = false;
      i -= take;
    }
    return buffer.toString();
  }

  final rupeesStr = formatIndian(rupees);
  final paiseStr = paise.toString().padLeft(2, '0');

  return '${negative ? '-₹' : '₹'}$rupeesStr.$paiseStr';
}