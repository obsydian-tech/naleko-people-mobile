import 'package:material_ui/material_ui.dart';

import '../ui/brand.dart';
import '../ui/theme.dart';

/// Hides a screen that shows a document as soon as the app is no longer the
/// one in use, so the phone's app switcher keeps no picture of it (NH-524).
class PrivacyCover extends StatefulWidget {
  const PrivacyCover({super.key, required this.child});

  final Widget child;

  @override
  State<PrivacyCover> createState() => _PrivacyCoverState();
}

class _PrivacyCoverState extends State<PrivacyCover>
    with WidgetsBindingObserver {
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = WidgetsBinding.instance.lifecycleState;
    _covered = now != null && now != AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      setState(() => _covered = state != AppLifecycleState.resumed);

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_covered)
        ColoredBox(
          key: const Key('privacy-cover'),
          color: context.colors.background,
          child: const Center(child: BrandMark()),
        ),
    ],
  );
}
