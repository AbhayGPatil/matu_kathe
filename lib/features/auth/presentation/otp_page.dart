import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/auth_notifier.dart';
import '../controllers/otp_notifier.dart';
import '../../chat/controllers/socket_notifier.dart';

class OtpPage extends ConsumerStatefulWidget {
  final String email;
  final String password;
  final String username; // userId

  const OtpPage({
    super.key,
    required this.email,
    required this.password,
    required this.username,
  });

  @override
  ConsumerState<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends ConsumerState<OtpPage> {
  bool _loading = false;
  String? _error;
  String? _info;

  // 6-digit OTP UI controllers
  final _otpControllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());

  String _otpValue() => _otpControllers.map((c) => c.text).join();

  void _clearOtp() {
    for (final c in _otpControllers) {
      c.clear();
    }
    _focusNodes.first.requestFocus();
  }

  void _handlePaste(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 6) return;

    for (int i = 0; i < 6; i++) {
      _otpControllers[i].text = digits[i];
    }
    _focusNodes.last.unfocus();
    setState(() {});
    // Optional: auto verify on paste complete
    _verify();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes.first.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _verify() async {
    final otp = _otpValue();

    if (otp.length != 6) {
      setState(() {
        _error = "Enter 6-digit OTP.";
        _info = null;
      });
      return;
    }

    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    final code = await ref
        .read(authNotifierProvider.notifier)
        .verifyOtp(widget.email, otp);

    setState(() => _loading = false);
    if (!mounted) return;

    if (code == 200) {
      final auth = ref.read(authNotifierProvider);
      if (auth is AuthAuthed) {
        ref.read(socketNotifierProvider.notifier).connect(auth.accessToken);
      }
      // go back to root; main.dart switches based on AuthAuthed
      Navigator.popUntil(context, (r) => r.isFirst);
    } else if (code == 400) {
      setState(() => _error = "Invalid OTP.");
    } else if (code == 410) {
      setState(() => _error = "OTP expired. Please resend.");
    } else if (code == 429) {
      setState(() => _error = "Too many attempts. Try later.");
    } else {
      setState(() => _error = "OTP verification failed.");
    }
  }

  Future<void> _resend() async {
    final otpState = ref.read(otpNotifierProvider);
    if (otpState.cooldownSeconds > 0 || _loading) return;

    setState(() {
      _error = null;
      _info = null;
    });

    final code = await ref
        .read(authNotifierProvider.notifier)
        .requestOtp(widget.email, widget.password, widget.username);

    if (!mounted) return;

    if (code == 200) {
      ref.read(otpNotifierProvider.notifier).startCooldown(seconds: 60);
      _clearOtp();
      setState(() => _info = "OTP resent to your email.");
    } else if (code == 409) {
      // depends on backend rules; safe message
      setState(() => _error = "This account already exists.");
    } else if (code == 400) {
      setState(() => _error = "Invalid details. Please go back and re-check.");
    } else if (code == 404) {
      setState(() => _error = "Route not found. Check /api prefix in baseUrl.");
    } else {
      setState(() => _error = "Failed to resend OTP.");
    }
  }

  Widget _otpBox(int index) {
    return SizedBox(
      width: 48,
      height: 56,
      child: RawKeyboardListener(
        focusNode: FocusNode(), // listener only
        onKey: (event) {
          if (event.logicalKey == LogicalKeyboardKey.backspace &&
              _otpControllers[index].text.isEmpty &&
              index > 0) {
            _focusNodes[index - 1].requestFocus();
            _otpControllers[index - 1].clear();
            setState(() {});
          }
        },
        child: TextField(
          controller: _otpControllers[index],
          focusNode: _focusNodes[index],
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 1,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            counterText: "",
            filled: true,
            fillColor: Theme.of(
              context,
            ).colorScheme.surfaceVariant.withOpacity(0.35),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
            ),
          ),
          onChanged: (v) {
            // Paste support if user pastes OTP into one field
            if (v.length > 1) {
              _handlePaste(v);
              return;
            }

            if (v.isNotEmpty) {
              if (index < 5) {
                _focusNodes[index + 1].requestFocus();
              } else {
                _focusNodes[index].unfocus();
                // auto verify on last digit
                _verify();
              }
            }
            setState(() {});
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final otpState = ref.watch(otpNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Verify OTP")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "User ID: ${widget.username}",
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "OTP sent to:",
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.email,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(6, (i) => _otpBox(i)),
              ),

              const SizedBox(height: 10),

              Row(
                children: [
                  TextButton(
                    onPressed: _loading ? null : _clearOtp,
                    child: const Text("Clear"),
                  ),
                  const Spacer(),
                  Text(
                    otpState.cooldownSeconds > 0
                        ? "Resend in ${otpState.cooldownSeconds}s"
                        : "Didn’t get OTP?",
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              if (_info != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _info!,
                    style: const TextStyle(color: Colors.green),
                  ),
                ),

              const SizedBox(height: 14),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _loading ? null : _verify,
                  child: _loading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text("Verify"),
                ),
              ),

              const SizedBox(height: 10),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton(
                  onPressed: (otpState.cooldownSeconds > 0 || _loading)
                      ? null
                      : _resend,
                  child: const Text("Resend OTP"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
