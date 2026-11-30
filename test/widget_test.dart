import 'package:flutter_test/flutter_test.dart';
import 'package:veda/core/app_state.dart';
import 'package:veda/main.dart';

void main() {
  testWidgets('VEDA app boots to auth', (tester) async {
    final state = AppState();
    await tester.pumpWidget(VedaApp(appState: state));
    await tester.pump();
    expect(find.text('VEDA'), findsOneWidget);
  });
}
