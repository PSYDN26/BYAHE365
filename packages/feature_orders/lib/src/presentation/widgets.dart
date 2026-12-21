import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:material_ui/material_ui.dart';

/// Shows an [AppFailure] (or any error) as a short snack bar.
void showFailure(BuildContext context, Object error) {
  final message = error is AppFailure
      ? error.message
      : 'Something went wrong. Please try again.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String failureText(Object e, String fallback) =>
    e is AppFailure ? e.message : fallback;

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.delivered => (BColors.okBg, BColors.okText),
      OrderStatus.declined ||
      OrderStatus.cancelled => (const Color(0xFFFEE4E2), BColors.danger),
      OrderStatus.placed ||
      OrderStatus.awaitingDeposit => (BColors.cream, BColors.orangeText),
      _ => (BColors.mint, BColors.greenDark),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(BRadius.pill),
      ),
      child: Text(
        status.label,
        style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

/// "Label ...... ₱123" row for totals.
class MoneyRow extends StatelessWidget {
  const MoneyRow(this.label, this.amount, {this.bold = false, super.key});

  final String label;
  final Money amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      fontSize: bold ? 16 : 14,
      color: bold ? BColors.ink : BColors.s700,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(amount.format(), style: style),
        ],
      ),
    );
  }
}

/// Network photo with a calm placeholder (photos are uploads, D25).
class Photo extends StatelessWidget {
  const Photo(
    this.url, {
    this.size = 64,
    this.icon = Icons.restaurant_rounded,
    super.key,
  });

  final String? url;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: BColors.mint,
      child: Icon(icon, color: BColors.green, size: size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

String serviceLabel(ServiceKind s) => switch (s) {
  ServiceKind.food => 'Food',
  ServiceKind.pasalubong => 'Pasalubong',
  ServiceKind.express => 'Express',
};

String sizeLabel(ParcelSize s) => switch (s) {
  ParcelSize.small => 'Small',
  ParcelSize.medium => 'Medium',
  ParcelSize.large => 'Large',
};
