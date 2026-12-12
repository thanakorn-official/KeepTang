import 'package:flutter/foundation.dart';

/// Longer than any dialog's closing animation.
const disposeDelay = Duration(seconds: 1);

/// Disposes controllers that a dialog used, once it has finished closing.
///
/// `showDialog` returns as soon as the dialog is popped, while it is still
/// animating away and still rebuilding its text fields. Disposing their
/// controllers right then throws "used after being disposed" (seen when Back
/// closes the type-the-Guest-ID dialog). Waiting a moment avoids that.
void disposeAfterClose(List<ChangeNotifier> controllers) {
  Future<void>.delayed(disposeDelay, () {
    for (final c in controllers) {
      c.dispose();
    }
  });
}
