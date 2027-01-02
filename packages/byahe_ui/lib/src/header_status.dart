import 'package:material_ui/material_ui.dart';

/// Puts one small status in every page header below it, such as the rider's
/// Online or Offline (B365-065). Set it once at the app root; an app that
/// does not set it shows nothing.
class HeaderStatusScope extends InheritedWidget {
  const HeaderStatusScope({
    required this.status,
    required super.child,
    super.key,
  });

  final Widget status;

  @override
  bool updateShouldNotify(HeaderStatusScope oldWidget) =>
      status != oldWidget.status;
}

/// The place in a header where the [HeaderStatusScope] status shows.
/// `MobileShell` and `PageHead` have it; add it to the `actions` of an
/// `AppBar`.
class HeaderStatus extends StatelessWidget {
  const HeaderStatus({super.key});

  static bool isSet(BuildContext context) => _of(context) != null;

  static Widget? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HeaderStatusScope>()?.status;

  @override
  Widget build(BuildContext context) => _of(context) ?? const SizedBox.shrink();
}
