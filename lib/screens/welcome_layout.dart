import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_words.dart';

/// The frame of sign-in and unlock: the mark and "Welcome" above the middle,
/// and [actions] at the bottom, where a thumb reaches. Scrolls when it must.
class WelcomeLayout extends StatelessWidget {
  const WelcomeLayout({super.key, required this.actions});

  final Widget actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, room) {
          final half = BoxConstraints(minHeight: room.maxHeight / 2);
          return SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: half,
                      child: Padding(
                        // The 12 below puts the mark where the prototype has it.
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            const BrandMark(),
                            const SizedBox(height: 26),
                            Semantics(
                              header: true,
                              child: Text(
                                appWords.welcome,
                                textAlign: TextAlign.center,
                                style: AppText.title(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: half,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: actions,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
