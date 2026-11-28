import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin/admin_home.dart';
import 'user/user_home.dart';

/// Routes by role: signed out -> sign in, admin -> admin, user -> directory.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.loadingRole) {
      return const Scaffold(
        backgroundColor: AppTheme.primary,
        body: Center(child: BrandMark(size: 64)),
      );
    }
    if (!auth.signedIn) return const AuthScreen();
    return auth.isAdmin ? const AdminHome() : const UserHome();
  }
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  bool _hide = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<AuthResult> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final r = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = r.error;
      _info = r.info;
    });
  }

  void _submit() {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    final auth = ref.read(authProvider.notifier);
    _run(() => _signUp
        ? auth.signUp(_email.text, _password.text)
        : auth.signIn(_email.text, _password.text));
  }

  @override
  Widget build(BuildContext context) {
    final cloud = ref.watch(campusProvider).isCloud;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The sign board.
            Container(
              color: AppTheme.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const BrandMark(size: 56),
                          const SizedBox(height: 28),
                          Text('Campus Navigator',
                              style: AppTheme.display(46, color: Colors.white, height: 0.95)),
                          const SizedBox(height: 10),
                          Text(AppTheme.tagline, style: AppTheme.display(24, color: AppTheme.accent, weight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          Text(
                            'Classrooms, exam halls, offices and labs at COMSATS Islamabad and Wah campuses, with walking directions.',
                            style: TextStyle(
                                fontSize: 16, height: 1.35, color: Colors.white.withValues(alpha: 0.75)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_signUp ? 'Create your account' : 'Welcome back',
                          style: AppTheme.display(30)),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                            labelText: 'Email', prefixIcon: Icon(Icons.mail_outline_rounded)),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: _hide,
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _hide ? 'Show password' : 'Hide password',
                            icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _hide = !_hide),
                          ),
                        ),
                      ),
                      if (_error != null) _Notice(text: _error!, error: true),
                      if (_info != null) _Notice(text: _info!, error: false),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : Text(_signUp ? 'Create account' : 'Sign in'),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _signUp = !_signUp;
                                  _error = null;
                                  _info = null;
                                }),
                        child: Text(_signUp
                            ? 'Already have an account? Sign in'
                            : 'New here? Create an account'),
                      ),
                      const SizedBox(height: 12),
                      const Row(children: [
                        Expanded(child: Divider()),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('or', style: TextStyle(color: AppTheme.muted)),
                        ),
                        Expanded(child: Divider()),
                      ]),
                      const SizedBox(height: 18),
                      GoogleSignInButton(
                        onPressed:
                            _busy ? null : () => _run(ref.read(authProvider.notifier).signInWithGoogle),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _busy ? null : () => ref.read(authProvider.notifier).continueAsGuest(),
                        child: const Text('Continue as guest'),
                      ),
                      if (!cloud) ...[
                        const SizedBox(height: 20),
                        const Text(
                          'Demo mode. Admin: $demoAdminEmail / $demoAdminPassword. '
                          'Visitor: $demoUserEmail / $demoUserPassword.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppTheme.muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final bool error;
  const _Notice({required this.text, required this.error});

  @override
  Widget build(BuildContext context) {
    final c = error ? const Color(0xFFC62828) : const Color(0xFF1F7A4D);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, color: c, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: c, fontSize: 14, height: 1.3))),
          ],
        ),
      ),
    );
  }
}

