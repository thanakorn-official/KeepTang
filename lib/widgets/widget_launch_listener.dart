import 'package:flutter/widgets.dart';

import '../services/home_widget_service.dart';

/// Acts on a home-screen widget button ("add", "scan") that opened the app:
/// once when the page appears, and each time the app comes back to the
/// front (the app may already have been open behind the home screen).
class WidgetLaunchListener extends StatefulWidget {
  const WidgetLaunchListener({
    super.key,
    required this.onAction,
    required this.child,
    this.takeAction = HomeWidgetService.takeAction,
  });

  final void Function(WidgetAction action) onAction;
  final Widget child;
  final Future<WidgetAction?> Function() takeAction;

  @override
  State<WidgetLaunchListener> createState() => _WidgetLaunchListenerState();
}

class _WidgetLaunchListenerState extends State<WidgetLaunchListener>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final action = await widget.takeAction();
    if (action != null && mounted) widget.onAction(action);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
