import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/auth_notifier.dart';
import '../../chat/controllers/socket_notifier.dart';
import '../../chat/controllers/chat_list_notifier.dart';
import '../../chat/presentation/chat_list_page.dart';
import 'register_page.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    final authNotifier = ref.read(authNotifierProvider.notifier);
    await authNotifier.login(_email.text.trim(), _pass.text);

    if (!mounted) return;

    final auth = ref.read(authNotifierProvider);
    if (auth is AuthAuthed) {
      // ✅ Connect socket for realtime
      ref.read(socketNotifierProvider.notifier).connect(auth.accessToken);

      // ✅ Load chats for this user immediately
      await ref
          .read(chatListNotifierProvider.notifier)
          .loadChats(auth.accessToken);

      if (!mounted) return;

      // ✅ Navigate to chat list (replace login screen)
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const ChatListPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final isLoading = auth is AuthLoading;
    final err = auth is AuthError ? auth.message : null;

    return Scaffold(
      appBar: AppBar(title: const Text("Login")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                const SizedBox(height: 10),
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
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(err, style: const TextStyle(color: Colors.red)),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : _login,
                    child: isLoading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text("Login"),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const RegisterPage(),
                            ),
                          );
                        },
                  child: const Text("Create new account"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
