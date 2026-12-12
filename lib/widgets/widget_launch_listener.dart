import 'package:flutter/widgets.dart';

import '../services/home_widget_service.dart';

/// Acts on a home-screen widget that opened the app: shows the account that
/// widget is set to. Checked once when the page appears, and each time the
/// app comes back to the front (it may already have been open behind the
/// home screen).
class WidgetLaunchListener extends StatefulWidget {
  const WidgetLaunchListener({
    super.key,
    required this.onOpenAccount,
    required this.child,
    this.takeOpenAccount = HomeWidgetService.takeOpenAccount,
  });

  /// [HomeWidgetService.allId] or an account name.
  final void Function(String account) onOpenAccount;
  final Widget child;
  final Future<String?> Function() takeOpenAccount;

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
    final account = await widget.takeOpenAccount();
    if (account != null && mounted) widget.onOpenAccount(account);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
