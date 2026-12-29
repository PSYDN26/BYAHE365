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
  const StatusChip(this.status, {this.label, super.key});

  final OrderStatus status;

  /// Other words for the status, such as whose turn it is.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.delivered => (context.colors.okBg, context.colors.okText),
      OrderStatus.declined ||
      OrderStatus.cancelled => (context.colors.dangerBg, context.colors.danger),
      OrderStatus.placed || OrderStatus.awaitingDeposit => (
        context.colors.cream,
        context.colors.orangeText,
      ),
      _ => (context.colors.mint, context.colors.greenDark),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(BRadius.pill),
      ),
      child: Text(
        label ?? status.label,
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
      color: bold ? context.colors.ink : context.colors.s700,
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
      color: context.colors.mint,
      child: Icon(icon, color: context.colors.green, size: size * 0.45),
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

/// 28 px +/- square with a 44 px tap area (prototype quantity control).
class QtyButton extends StatelessWidget {
  const QtyButton(
    this.icon, {
    required this.label,
    required this.filled,
    required this.onTap,
    this.color = BColors.green,
    super.key,
  });

  final FaIconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? color : context.colors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color, width: 1.5),
            ),
            child: FaIcon(
              icon,
              size: 11,
              color: filled ? Colors.white : color,
            ),
          ),
        ),
      ),
    ),
  );
}

/// White card with a small title row (prototype checkout sections).
class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
    super.key,
  });

  final String title;
  final FaIconData? icon;
  final Widget child;

  /// Small action at the right of the title, such as "Add".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: BCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                FaIcon(icon, size: 12, color: context.colors.green),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title,
                  style: context.bText(13, weight: FontWeight.w800),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );
}

/// Selectable box: green border and mint fill when [selected].
class ChoiceBox extends StatelessWidget {
  const ChoiceBox({
    required this.selected,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.trailing,
    super.key,
  });

  final bool selected;
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: onTap != null,
    child: Material(
      color: selected ? context.colors.mint : context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? context.colors.green : context.colors.s200,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              leading ??
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? context.colors.fill
                          : context.colors.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected
                            ? context.colors.green
                            : context.colors.s300,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const FaIcon(
                            FontAwesomeIcons.check,
                            size: 11,
                            color: Colors.white,
                          )
                        : null,
                  ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.bText(13, weight: FontWeight.w800),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: context.bText(11, color: context.colors.s500),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
  );
}
