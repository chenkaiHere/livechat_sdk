import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livechat_sdk_example/main.dart';

void main() {
  testWidgets('initializing without a license shows an error', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.tap(find.text('Initialize'));
    await tester.pump();
    expect(find.textContaining('must not be empty'), findsOneWidget);
  });
}
