import 'package:material_ui/material_ui.dart';

import 'ui/shell.dart';
import 'ui/theme.dart';

void main() {
  runApp(const NalekoPeopleApp());
}

class NalekoPeopleApp extends StatelessWidget {
  const NalekoPeopleApp({super.key, this.platform});

  static const name = 'Naleko People';

  /// Only tests set this, to see the other phone's look.
  final TargetPlatform? platform;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: name,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.light, platform: platform),
      darkTheme: buildAppTheme(brightness: Brightness.dark, platform: platform),
      home: const AppShell(),
    );
  }
}
