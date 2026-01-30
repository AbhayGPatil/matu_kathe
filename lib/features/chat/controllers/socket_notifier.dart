import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config.dart';
import '../../../providers.dart';

class SocketState {
  final bool connected;
  const SocketState({required this.connected});
}

class SocketNotifier extends Notifier<SocketState> {
  @override
  SocketState build() {
    ref.onDispose(_disconnect);
    return const SocketState(connected: false);
  }

  void connect(String jwt) {
    final socket = ref.read(socketServiceProvider);

    socket.connect(socketUrl: AppConfig.socketUrl, jwt: jwt);

    socket.onConnected.listen((isConn) {
      state = SocketState(connected: isConn);
    });
  }

  void _disconnect() {
    ref.read(socketServiceProvider).disconnect();
  }
}

final socketNotifierProvider = NotifierProvider<SocketNotifier, SocketState>(
  SocketNotifier.new,
);
