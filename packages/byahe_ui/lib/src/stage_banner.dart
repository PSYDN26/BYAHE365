import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Corner ribbon for non-production builds ("DEV", "STAGING"), so testers
/// never mistake a test build for the live app. Pass `null` for production.
class StageBanner extends StatelessWidget {
  const StageBanner({required this.label, required this.child, super.key});

  final String? label;
  final Widget child;

  @override
  Widget build(BuildContext context) => label == null
      ? child
      : Banner(
          message: label!.toUpperCase(),
          location: BannerLocation.topEnd,
          color: BColors.orangeDeep,
          child: child,
        );
}

/// Small pill that says whether the build reached the backend.
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({required this.ok, required this.label, super.key});

  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: ok ? BColors.okBg : BColors.cream,
      borderRadius: BorderRadius.circular(BRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
          size: 16,
          color: ok ? BColors.okText : BColors.orangeText,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ok ? BColors.okText : BColors.orangeText,
            ),
          ),
        ),
      ],
    ),
  );
}
