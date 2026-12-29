import 'dart:async';

import 'package:byahe_ui/src/kit.dart';
import 'package:byahe_ui/src/palette.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Look of an [ActionButton].
enum ActionButtonVariant {
  primary,
  accent,
  outline,

  /// Cancel / decline: light red fill with a red border (prototype).
  danger,
}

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
    final fg = switch (widget.variant) {
      ActionButtonVariant.outline => context.colors.green,
      ActionButtonVariant.danger => context.colors.dangerText,
      _ => Colors.white,
    };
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
    // Approved prototype look: teal or orange gradient with a soft shadow,
    // outline = white with a teal border. Height 50, radius 14, bold text.
    final radius = BorderRadius.circular(BRadius.control);
    final Widget button;
    if (widget.variant == ActionButtonVariant.danger) {
      button = OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, 50),
          backgroundColor: context.colors.dangerSoft,
          foregroundColor: context.colors.dangerText,
          side: BorderSide(
            color: enabled ? context.colors.dangerLine : context.colors.s300,
            width: 1.5,
          ),
          textStyle: context.bText(14, weight: FontWeight.w700),
        ),
        onPressed: onPressed,
        child: child,
      );
    } else if (widget.variant == ActionButtonVariant.outline) {
      button = OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, 50),
          foregroundColor: context.colors.green,
          side: BorderSide(
            color: enabled ? context.colors.green : context.colors.s300,
            width: 1.5,
          ),
          textStyle: context.bText(15, weight: FontWeight.w800),
        ),
        onPressed: onPressed,
        child: child,
      );
    } else {
      final gradient = widget.variant == ActionButtonVariant.accent
          ? kOrangeGradient
          : BColors.grad;
      final glow = widget.variant == ActionButtonVariant.accent
          ? BColors.orange
          : BColors.green;
      button = DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled || _busy ? gradient : null,
          color: enabled || _busy ? null : context.colors.s300,
          borderRadius: radius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: glow.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            shadowColor: Colors.transparent,
            minimumSize: const Size(kMinTouchTarget, 50),
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle: context.bText(15, weight: FontWeight.w800),
          ),
          onPressed: onPressed,
          child: child,
        ),
      );
    }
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
