import 'package:byahe_ui/src/action_button.dart';
import 'package:byahe_ui/src/palette.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Standard loading state.
class LoadingView extends StatelessWidget {
  const LoadingView({this.message, super.key});

  final String? message;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(color: context.colors.green),
        if (message != null) ...[
          const SizedBox(height: BSpace.md),
          Text(message!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    ),
  );
}

/// Standard empty state: icon, title, short text, optional action.
class EmptyView extends StatelessWidget {
  const EmptyView({
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(BSpace.lg),
              decoration: BoxDecoration(
                color: context.colors.mint,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: context.colors.green),
            ),
            const SizedBox(height: BSpace.lg),
            Text(title, style: text.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: BSpace.sm),
              Text(
                message!,
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: BSpace.xl),
              ActionButton(
                label: actionLabel!,
                onPressed: onAction,
                expand: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard error state with a retry button.
class ErrorView extends StatelessWidget {
  const ErrorView({required this.message, this.onRetry, super.key});

  final String message;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) => EmptyView(
    icon: Icons.wifi_off_rounded,
    title: 'Something went wrong',
    message: message,
    actionLabel: onRetry == null ? null : 'Try again',
    onAction: onRetry,
  );
}
