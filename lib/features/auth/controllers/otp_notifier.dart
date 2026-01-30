import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OtpState {
  final int cooldownSeconds; // 0 means can resend
  final String? error;

  const OtpState({required this.cooldownSeconds, this.error});

  OtpState copyWith({int? cooldownSeconds, String? error}) {
    return OtpState(
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      error: error,
    );
  }
}

class OtpNotifier extends Notifier<OtpState> {
  Timer? _timer;

  @override
  OtpState build() {
    ref.onDispose(() => _timer?.cancel());
    return const OtpState(cooldownSeconds: 0);
  }

  void startCooldown({int seconds = 60}) {
    _timer?.cancel();
    state = state.copyWith(cooldownSeconds: seconds, error: null);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final next = state.cooldownSeconds - 1;
      if (next <= 0) {
        t.cancel();
        state = state.copyWith(cooldownSeconds: 0);
      } else {
        state = state.copyWith(cooldownSeconds: next);
      }
    });
  }

  void setError(String? msg) => state = state.copyWith(error: msg);
}

final otpNotifierProvider = NotifierProvider<OtpNotifier, OtpState>(
  OtpNotifier.new,
);
