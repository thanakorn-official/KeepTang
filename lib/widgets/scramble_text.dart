import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// A [Text] that, when its string changes (e.g. the app language), rolls
/// every letter through random characters until it lands on the right one.
/// Neighbouring letters roll in opposite directions (up, down, up, ...).
///
/// The whole effect lasts [duration] (well under half a second), updates at
/// ~25 fps and only builds widgets for the letters still rolling, so it stays
/// light even with many labels on screen. Long strings, hidden routes and
/// "reduce motion" skip the effect and just show the new text.
class ScrambleText extends StatefulWidget {
  const ScrambleText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.semanticsLabel,
    this.textScaler,
    this.duration = const Duration(milliseconds: 460),
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final String? semanticsLabel;
  final TextScaler? textScaler;
  final Duration duration;

  @override
  State<ScrambleText> createState() => _ScrambleTextState();
}

class _ScrambleTextState extends State<ScrambleText>
    with SingleTickerProviderStateMixin {
  static const _thai = 'กขคงจฉชซญดตถทนบปผฝพฟภมยรลวศษสหอฮ';
  static const _latin = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const _maxClusters = 36;
  static const _frameMs = 40;
  // Built once: a RegExp per letter per frame was the hot spot when every
  // label on screen rolled at the same time.
  static final _letterRe = RegExp(r'[A-Za-zก-ฮ]');
  static final _thaiRe = RegExp(r'[ก-๙]');
  static final _thaiPool = _thai.runes.toList(growable: false);
  static final _latinPool = _latin.runes.toList(growable: false);

  /// Labels rolling right now; past the cap new ones just show the text.
  static int _active = 0;
  static const _maxActive = 24;
  bool _counted = false;

  late final Ticker _ticker = createTicker(_onTick);
  final _rng = math.Random();
  List<String> _target = const [];
  int _frame = -1;
  bool _running = false;

  @override
  void didUpdateWidget(ScrambleText old) {
    super.didUpdateWidget(old);
    if (old.data == widget.data) return;
    _target = widget.data.characters.toList();
    final animate = _target.length <= _maxClusters &&
        old.data.isNotEmpty &&
        TickerMode.valuesOf(context).enabled &&
        MediaQuery.maybeDisableAnimationsOf(context) != true;
    if (!animate || (!_counted && _active >= _maxActive)) {
      _stop();
      return;
    }
    if (!_counted) {
      _counted = true;
      _active++;
    }
    _frame = -1;
    _running = true;
    _ticker
      ..stop()
      ..start();
  }

  void _stop() {
    _running = false;
    if (_counted) {
      _counted = false;
      _active--;
    }
    if (_ticker.isActive) _ticker.stop();
  }

  void _onTick(Duration elapsed) {
    final f = elapsed.inMilliseconds ~/ _frameMs;
    if (elapsed >= widget.duration) {
      _stop();
      setState(() {});
      return;
    }
    if (f != _frame) setState(() => _frame = f);
  }

  @override
  void dispose() {
    if (_counted) _active--;
    _counted = false;
    _ticker.dispose();
    super.dispose();
  }

  bool _isLetter(String c) => _letterRe.hasMatch(c);

  String _random(String like) {
    final pool = _thaiRe.hasMatch(like) ? _thaiPool : _latinPool;
    return String.fromCharCode(pool[_rng.nextInt(pool.length)]);
  }

  @override
  Widget build(BuildContext context) {
    final plain = Text(
      widget.data,
      style: widget.style,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      softWrap: widget.softWrap,
      semanticsLabel: widget.semanticsLabel,
      textScaler: widget.textScaler,
    );
    if (!_running || _frame < 0 || _target.isEmpty) return plain;

    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final size = base.fontSize ?? 14;
    final cell = size * (base.height ?? 1.4);
    final frames = widget.duration.inMilliseconds ~/ _frameMs;
    final n = _target.length;

    final spans = <InlineSpan>[];
    for (var i = 0; i < n; i++) {
      final ch = _target[i];
      // Letters settle left to right, the last one right at the end.
      final settleAt = (frames * (.3 + .7 * (i + 1) / n)).floor() - 1;
      if (!_isLetter(ch) || _frame >= settleAt) {
        spans.add(TextSpan(text: ch));
        continue;
      }
      final up = i.isEven;
      // 0..1 across the roll; the glyph slides out of its slot and the next
      // random one slides in from the opposite side.
      final phase = ((_frame + i) % 3) / 3;
      final dy = (up ? -1 : 1) * (1 - phase) * cell * .55;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: SizedBox(
          height: cell,
          child: ClipRect(
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Text(_random(ch), style: base),
            ),
          ),
        ),
      ));
    }
    return Semantics(
      label: widget.semanticsLabel ?? widget.data,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(children: spans),
        style: widget.style,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        softWrap: widget.softWrap,
        textScaler: widget.textScaler,
      ),
    );
  }
}
