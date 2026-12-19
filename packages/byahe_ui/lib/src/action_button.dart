import 'dart:async';

import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Look of an [ActionButton].
enum ActionButtonVariant { primary, accent, outline }

/// The only button for actions that change data (layer 1 of "No double actions").
///
/// While [onPressed] runs, the button is disabled and shows a spinner, so a
/// second tap cannot start the same request again. The server still checks
/// the Idempotency-Key (layers 2 to 5); this button is not the only guard.
class ActionButton extends StatefulWidget {
  const ActionButton({
    required this.label,
    required this.onPressed,
    this.variant = ActionButtonVariant.primary,
    this.icon,
    this.expand = true,
    super.key,
  });

  final String label;

  /// Async action. `null` disables the button.
  final Future<void> Function()? onPressed;
  final ActionButtonVariant variant;
  final IconData? icon;
  final bool expand;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    final action = widget.onPressed;
    if (_busy || action == null) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error, stack) {
      // The caller should map errors to a message. Anything that escapes is
      // reported, never swallowed, and the button unlocks for a retry.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'byahe_ui',
          context: ErrorDescription(
            'while running ActionButton "${widget.label}"',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !_busy;
    final fg = widget.variant == ActionButtonVariant.outline
        ? BColors.green
        : Colors.white;
    final child = _busy
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 20),
                const SizedBox(width: BSpace.sm),
              ],
              Flexible(
                child: Text(widget.label, overflow: TextOverflow.ellipsis),
              ),
            ],
          );
    final onPressed = enabled ? () => unawaited(_run()) : null;
    final button = switch (widget.variant) {
      ActionButtonVariant.primary => FilledButton(
        onPressed: onPressed,
        child: child,
      ),
      ActionButtonVariant.accent => FilledButton(
        style: FilledButton.styleFrom(backgroundColor: BColors.orange),
        onPressed: onPressed,
        child: child,
      ),
      ActionButtonVariant.outline => OutlinedButton(
        onPressed: onPressed,
        child: child,
      ),
    };
    return Semantics(
      button: true,
      enabled: enabled,
      label: _busy ? '${widget.label}, working' : null,
      child: widget.expand
          ? SizedBox(width: double.infinity, child: button)
          : button,
    );
  }
}
