import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:wasel/app/wasel_app.dart';
import 'package:wasel/core/settings/app_settings_controller.dart';

void main() {
  testWidgets('WASEL dashboard renders in Arabic by default', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppSettingsController(),
        child: const WaselApp(),
      ),
    );

    expect(find.text('WASEL'), findsOneWidget);
    expect(find.text('كل ملفاتك في مكان واحد'), findsOneWidget);
  });
}
