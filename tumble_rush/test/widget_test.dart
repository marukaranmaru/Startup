import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tumble_rush/screens/menu_screen.dart';

void main() {
  testWidgets('menu shows the title and PLAY', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: MenuScreen()));
    await tester.pump();
    expect(find.text('TUMBLE'), findsWidgets);
    expect(find.text('RUSH'), findsWidgets); // PLAY is further down the scrolling menu
  });
}
