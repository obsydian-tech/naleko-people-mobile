import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const NalekoPeopleApp());
}

class NalekoPeopleApp extends StatelessWidget {
  const NalekoPeopleApp({super.key});

  static const name = 'Naleko People';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: name,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(),
      darkTheme: ThemeData(brightness: Brightness.dark),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Text(
            NalekoPeopleApp.name,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
      ),
    );
  }
}
