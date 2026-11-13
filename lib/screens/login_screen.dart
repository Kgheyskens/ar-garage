import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services.dart';
import '../widgets/btn_text.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await Services.auth.register(_name.text.trim(), _email.text.trim(), _password.text);
      } else {
        await Services.auth.signIn(_email.text.trim(), _password.text);
      }
      // GoRouter stuurt door naar de garage zodra de auth-status verandert.
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Image.asset('assets/branding/logo.png', width: 180, height: 180)),
                const SizedBox(height: 12),
                Text('Scan. Tune. Race.',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70),
                    textAlign: TextAlign.center),
                const SizedBox(height: 32),
                if (_register) ...[
                  TextField(controller: _name, decoration: const InputDecoration(labelText: 'Naam')),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail'),
                ),
                const SizedBox(height: 12),
                TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Wachtwoord')),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: BtnText(_register ? 'Account aanmaken' : 'Inloggen'),
                ),
                TextButton(
                  onPressed: () => setState(() => _register = !_register),
                  child: BtnText(_register ? 'Al een account? Inloggen' : 'Nieuw? Account aanmaken'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
