import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'parts.dart';
import 'theme.dart';

/// A row for a number that is kept hidden until the person asks to see it: the
/// small name above, the number under it, an eye at the end (`secret` in the
/// approved prototype). It holds nothing itself: the number it is given is
/// drawn while it is given, and gone the moment it is not. The number cannot
/// be selected or copied.
class SecretRow extends StatelessWidget {
  const SecretRow({
    super.key,
    required this.label,
    required this.hidden,
    required this.readOut,
    required this.showWord,
    required this.hideWord,
    required this.onTap,
    this.shown,
    this.lines = const [],
  });

  /// "Account", "ID number".
  final String label;

  /// What stands there while hidden, such as "•••• 4417".
  final String hidden;

  /// How a screen reader says the hidden number, such as "hidden, last four
  /// digits 4417". The dots are never read.
  final String readOut;

  /// "Show" and "Hide", joined to [label] for the eye button.
  final String showWord;
  final String hideWord;

  /// Null while hidden.
  final String? shown;

  /// Small words under a shown number, such as bank, branch and type.
  final List<String> lines;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final open = shown != null;
    return Pressable(
      onTap: onTap,
      haptic: false,
      semanticLabel: '${open ? hideWord : showWord} $label',
      semanticValue: open ? [shown!, ...lines].join(', ') : readOut,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppText.small(context)),
                    Text(
                      open ? shown! : hidden,
                      key: const Key('secret-value'),
                      style: AppText.strong(context).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    for (final line in lines)
                      Text(line, style: AppText.small(context)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                open ? AppIcons.eyeOff : AppIcons.eye,
                size: 18,
                color: c.subtle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
