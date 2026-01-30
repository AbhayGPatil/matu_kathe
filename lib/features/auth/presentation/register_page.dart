import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/auth_notifier.dart';
import '../controllers/otp_notifier.dart';
import 'otp_page.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();

  final _username = TextEditingController(); // userId
  final _email = TextEditingController();
  final _pass = TextEditingController();

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final username = _username.text.trim();
    final email = _email.text.trim();
    final password = _pass.text;

    final code = await ref
        .read(authNotifierProvider.notifier)
        .requestOtp(email, password, username);

    setState(() => _loading = false);
    if (!mounted) return;

    if (code == 200) {
      // CR doc: resend cooldown 60s :contentReference[oaicite:2]{index=2}
      ref.read(otpNotifierProvider.notifier).startCooldown(seconds: 60);

      // Pass username + password to OTP page (needed for resend; no storage)
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              OtpPage(email: email, password: password, username: username),
        ),
      );
    } else if (code == 409) {
      // backend might use 409 for email/username taken
      setState(() => _error = "User ID or Email already taken.");
    } else if (code == 400) {
      setState(() => _error = "Invalid inputs. Check email/password/user ID.");
    } else if (code == 404) {
      setState(
        () => _error = "API route not found. Check baseUrl + /api prefix.",
      );
    } else {
      setState(() => _error = "Could not request OTP. Please try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Register")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                const SizedBox(height: 10),

                // User ID / username
                TextFormField(
                  controller: _username,
                  decoration: const InputDecoration(
                    labelText: "User ID (username)",
                    hintText: "e.g. abhy_01",
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final s = (v ?? "").trim();
                    if (s.isEmpty) return "User ID is required";
                    if (s.length < 4) return "User ID must be at least 4 chars";
                    if (!RegExp(r'^[a-zA-Z0-9_\.]+$').hasMatch(s)) {
                      return "Only letters, numbers, _ and . allowed";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),

                // Email
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: "Email",
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final s = (v ?? "").trim();
                    if (s.isEmpty) return "Email is required";
                    if (!s.contains("@")) return "Enter a valid email";
                    return null;
                  },
                ),
                const SizedBox(height: 12),

                // Password
                TextFormField(
                  controller: _pass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: "Password",
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final s = (v ?? "");
                    if (s.isEmpty) return "Password is required";
                    if (s.length < 8) return "Min 8 characters";
                    return null;
                  },
                ),

                const SizedBox(height: 14),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _requestOtp,
                    child: _loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text("Request OTP"),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "We will send an OTP to your email for verification.",
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
