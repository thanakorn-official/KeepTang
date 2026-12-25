/// Only the Windows program can reach NOAH (see noah_bridge_web.dart).
bool get noahReachable => false;

Future<bool> sendToNoah(String text) async => false;
