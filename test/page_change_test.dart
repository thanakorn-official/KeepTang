import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/utils/app_theme.dart';

/// Going to another page and back: there is always a page to look at. From
/// 1.5.15 to 1.5.19 both pages faded at the same time, so every press of Back
/// went through a blank white (or black) screen.
void main() {
  /// How much of [finder] is left after every fade around it.
  double visible(WidgetTester tester, Finder finder) {
    if (finder.evaluate().isEmpty) return 0;
    var left = 1.0;
    finder.evaluate().first.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is FadeTransition) left *= widget.opacity.value;
      if (widget is Opacity) left *= widget.opacity;
      if (widget is Offstage && widget.offstage) left = 0;
      return true;
    });
    return left;
  }

  Widget page(String text, {VoidCallback? onTap}) => Scaffold(
        // As the app's own pages are: clear, over their own background.
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text('bar of $text')),
        body: TextButton(onPressed: onTap, child: Text(text)),
      );

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('a page is always there on the way ($platform)',
        (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(MaterialApp(
        theme: AppThemes.lightTheme(),
        home: Builder(
          builder: (context) => page('first',
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => page('second')))),
        ),
      ));

      Future<double> least(Future<void> Function() go) async {
        await go();
        await tester.pump();
        var least = 1.0;
        for (var ms = 0; ms < 700; ms += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          final most = [
            visible(tester, find.text('first', skipOffstage: false)),
            visible(tester, find.text('second', skipOffstage: false)),
          ].reduce((a, b) => a > b ? a : b);
          if (most < least) least = most;
        }
        await tester.pumpAndSettle();
        return least;
      }

      expect(
          await least(() => tester.tap(find.text('first'))), greaterThan(.5));
      expect(find.text('second'), findsOneWidget);
      expect(await least(() => tester.pageBack()), greaterThan(.5));
      expect(find.text('first'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('the clock and battery of the phone can be read on every page',
      (tester) async {
    for (final (theme, icons) in [
      (AppThemes.lightTheme(), Brightness.dark),
      (AppThemes.darkTheme(), Brightness.light),
    ]) {
      await tester.pumpWidget(MaterialApp(theme: theme, home: page('x')));
      await tester.pumpAndSettle();
      // The bar is clear; its icons used to be white in the light theme too.
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, icons,
          reason: '${theme.brightness}');
    }
  });
}
