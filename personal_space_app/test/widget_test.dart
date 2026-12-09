import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/main.dart';

void main() {
  testWidgets('shows backend setup instead of the Flutter demo', (
    WidgetTester tester,
  ) async {
    const credentialChannel = MethodChannel(
      'com.personalspace/credential_store',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(credentialChannel, (call) async => null);
    await tester.pumpWidget(const PersonalSpaceApp());
    await tester.pumpAndSettle();

    expect(find.text('Connection & AI Settings'), findsOneWidget);
    expect(find.text('Flutter Demo'), findsNothing);
    expect(find.text('Backend URL'), findsOneWidget);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(credentialChannel, null);
  });

  testWidgets('recovers when Windows cannot read the saved API key', (
    WidgetTester tester,
  ) async {
    const credentialChannel = MethodChannel(
      'com.personalspace/credential_store',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(credentialChannel, (call) async {
          if (call.method == 'read' &&
              (call.arguments as Map)['key'] == 'local_api_key') {
            throw PlatformException(
              code: 'credential_read_failed',
              message: 'Windows Credential Manager could not read the setting.',
            );
          }
          return null;
        });

    await tester.pumpWidget(const PersonalSpaceApp());
    await tester.pumpAndSettle();

    expect(find.text('Connection & AI Settings'), findsOneWidget);
    expect(find.text('Local API key'), findsOneWidget);
    expect(
      find.text(
        'Windows could not access the saved API key. Enter it again and choose Save & Connect.',
      ),
      findsOneWidget,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(credentialChannel, null);
  });
}
