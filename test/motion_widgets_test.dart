import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/motion.dart';

class _ProbeChild extends StatefulWidget {
  const _ProbeChild();

  @override
  State<_ProbeChild> createState() => _ProbeChildState();
}

class _ProbeChildState extends State<_ProbeChild> {
  @override
  Widget build(BuildContext context) => const Text('probe');
}

void main() {
  Widget wrap(Widget child, {required bool reduceMotion}) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: Center(child: child),
          ),
        ),
      );

  group('StaggeredEntrance', () {
    testWidgets('animates when reduce motion is off', (tester) async {
      await tester.pumpWidget(
        wrap(
          const StaggeredEntrance(index: 2, child: Text('item')),
          reduceMotion: false,
        ),
      );
      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
      expect(find.text('item'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('skips animation when disableAnimations is true',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          const StaggeredEntrance(index: 2, child: Text('item')),
          reduceMotion: true,
        ),
      );
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.text('item'), findsOneWidget);
    });
  });

  group('PressableScale', () {
    testWidgets(
        'uses AnimatedScale when reduce motion is off and enforces 48dp',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          PressableScale(
            onTap: () => tapped = true,
            child: const Text('tap'),
          ),
          reduceMotion: false,
        ),
      );

      expect(find.byType(AnimatedScale), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.button == true,
        ),
        findsOneWidget,
      );

      final size = tester.getSize(find.byType(PressableScale));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('tap'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets('skips AnimatedScale when disableAnimations is true',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          PressableScale(
            onTap: () => tapped = true,
            child: const Text('tap'),
          ),
          reduceMotion: true,
        ),
      );

      expect(find.byType(AnimatedScale), findsNothing);
      expect(find.text('tap'), findsOneWidget);

      final size = tester.getSize(find.byType(PressableScale));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('tap'));
      expect(tapped, isTrue);
    });

    testWidgets('preserves parent min width constraints for child',
        (tester) async {
      const childKey = Key('stretched-child');
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: PressableScale(
              onTap: () {},
              child: const SizedBox(
                key: childKey,
                height: 20,
                child: Text('stretch'),
              ),
            ),
          ),
          reduceMotion: false,
        ),
      );

      final childSize = tester.getSize(find.byKey(childKey));
      final pressableSize = tester.getSize(find.byType(PressableScale));
      expect(childSize.width, 300);
      expect(pressableSize.width, 300);
      expect(pressableSize.height, greaterThanOrEqualTo(48));
    });

    testWidgets('preserves child State instance when focus changes via Tab',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PressableScale(
                onTap: () {},
                child: const _ProbeChild(),
              ),
              PressableScale(
                onTap: () {},
                child: const Text('next'),
              ),
            ],
          ),
          reduceMotion: false,
        ),
      );

      final stateBefore =
          tester.state<_ProbeChildState>(find.byType(_ProbeChild));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        tester.state<_ProbeChildState>(find.byType(_ProbeChild)),
        same(stateBefore),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        tester.state<_ProbeChildState>(find.byType(_ProbeChild)),
        same(stateBefore),
      );
    });

    testWidgets('supports getDryLayout on PressableScale render object',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          PressableScale(
            onTap: () {},
            child: const SizedBox(width: 20, height: 20),
          ),
          reduceMotion: false,
        ),
      );

      final renderObject =
          tester.renderObject<RenderBox>(find.byType(PressableScale));
      final drySize =
          renderObject.getDryLayout(const BoxConstraints(maxWidth: 200));
      expect(drySize.width, 48);
      expect(drySize.height, 48);

      final stretchedDrySize = renderObject.getDryLayout(
        const BoxConstraints.tightFor(width: 160),
      );
      expect(stretchedDrySize.width, 160);
      expect(stretchedDrySize.height, 48);
    });
  });

  group('FadeSwitcher & AnimatedAmountText', () {
    testWidgets('FadeSwitcher skips AnimatedSwitcher on reduce motion',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          const FadeSwitcher(child: Text('content')),
          reduceMotion: true,
        ),
      );
      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets(
        'AnimatedAmountText skips TweenAnimationBuilder on reduce motion',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          AnimatedAmountText(
            value: 1250.5,
            formatter: (v) => v.toStringAsFixed(2),
          ),
          reduceMotion: true,
        ),
      );
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.text('1250.50'), findsOneWidget);
    });
  });
}
