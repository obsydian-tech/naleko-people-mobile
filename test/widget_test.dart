import 'package:flutter_test/flutter_test.dart';

import 'package:people_mobile/main.dart';

void main() {
  testWidgets('shows the app name', (tester) async {
    await tester.pumpWidget(const NalekoPeopleApp());

    expect(find.text('Naleko People'), findsOneWidget);
  });
}
