import 'package:material_ui/material_ui.dart';

import '../ui/brand.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'words.dart';

/// A full screen on the way to sending a document: what scrolls, and the
/// buttons at the bottom.
class FlowPage extends StatelessWidget {
  const FlowPage({
    super.key,
    this.title,
    this.onBack,
    this.centred = false,
    required this.children,
    this.footer = const [],
  });

  /// The small title at the top, between Back and the edge.
  final String? title;

  /// What scrolls sits in the middle of the room, when it fits.
  final bool centred;

  /// Null: no way back from here, and the mark stands in its place.
  final VoidCallback? onBack;
  final List<Widget> children;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
              child: Row(
                children: [
                  if (onBack == null)
                    const SizedBox.square(
                      dimension: 44,
                      child: Center(child: BrandMark(size: 0.42)),
                    )
                  else
                    Pressable(
                      key: const Key('back'),
                      onTap: onBack,
                      semanticLabel: onboardingWords.back,
                      radius: 22,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.fill,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(AppIcons.chevronLeft, color: c.ink),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      title ?? '',
                      textAlign: TextAlign.center,
                      style: AppText.label(context),
                    ),
                  ),
                  const SizedBox.square(dimension: 44),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, room) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: centred ? room.maxHeight - 24 : 0,
                    ),
                    child: Column(
                      mainAxisAlignment: centred
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
            if (footer.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: footer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
