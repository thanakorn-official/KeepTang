import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';

/// [showModalBottomSheet] that keeps its content clear of the system
/// navigation bar (three-button or gesture bar).
///
/// Flutter's own `useSafeArea` only protects the top and sides, so with an
/// edge-to-edge window the confirm buttons at the bottom of a sheet end up
/// under the navigation bar. Wrapping every sheet in a bottom [SafeArea]
/// fixes that in one place; the keyboard still pushes the sheet up as before
/// (the safe-area padding is zero while the keyboard is open).
Future<T?> showSafeSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
  ShapeBorder? shape,
}) {
  final reduceMotion = AppMotion.reduced(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    shape: shape,
    sheetAnimationStyle: reduceMotion
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: AppMotion.medium,
            reverseDuration: AppMotion.short,
            curve: AppMotion.emphasized,
          ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Builder(builder: builder),
    ),
  );
}
