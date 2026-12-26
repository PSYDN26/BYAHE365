import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Marks non-production builds ("DEV", "STAGING"), so testers never mistake
/// a test build for the live app. Pass `null` for production.
///
/// A small pill in the bottom-left corner: the stage in orange, then
/// [buildLabel] (e.g. "v0.1.0 · build 123 · 608929b") so a bug report can
/// name the build. It used to be a diagonal top-right ribbon, which covered
/// the profile picture on phones (Playwright report, Dec 24).
class StageBanner extends StatelessWidget {
  const StageBanner({
    required this.label,
    required this.child,
    this.buildLabel,
    super.key,
  });

  final String? label;
  final String? buildLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final stage = label;
    if (stage == null) return child;
    final b = buildLabel;
    const text = TextStyle(
      fontSize: 9,
      color: Colors.white,
      decoration: TextDecoration.none,
      fontWeight: FontWeight.w700,
    );
    return Stack(
      children: [
        child,
        Positioned(
          left: 6,
          bottom: MediaQuery.paddingOf(context).bottom + 2,
          child: IgnorePointer(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ClipRRect(
                key: const Key('build-tag'),
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      key: const Key('stage-tag'),
                      color: BColors.orangeDeep,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(stage.toUpperCase(), style: text),
                    ),
                    if (b != null)
                      Container(
                        color: const Color(0x99061A20),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          b,
                          style: text.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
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
