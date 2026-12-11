import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/content_width.dart';

void main() {
  Future<Size> sizeAt(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ContentWidth(
          child: ListView(children: const [
            SizedBox(key: ValueKey('row'), height: 50),
          ]),
        ),
      ),
    ));
    return tester.getSize(find.byKey(const ValueKey('row')));
  }

  testWidgets('on a phone the page keeps its full width', (tester) async {
    expect((await sizeAt(tester, 412)).width, 412);
  });

  testWidgets('on a tablet the content stays readable and centred',
      (tester) async {
    expect((await sizeAt(tester, 1280)).width, 720);
    expect(tester.getTopLeft(find.byKey(const ValueKey('row'))).dx,
        (1280 - 720) / 2);
  });
}
