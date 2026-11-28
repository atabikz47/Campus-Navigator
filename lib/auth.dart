import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'store.dart';

const demoAdminEmail = 'admin@campus.edu';
const demoAdminPassword = 'admin123';
const demoUserEmail = 'user@campus.edu';
const demoUserPassword = 'user123';

class AuthState {
  final String? email;
  final String? role; // 'admin' | 'user' | null when signed out
  final bool guest;
  final bool loadingRole;

  const AuthState({this.email, this.role, this.guest = false, this.loadingRole = false});

  bool get signedIn => role != null;
  bool get isAdmin => role == 'admin';
}

/// (error, info): error is shown in red, info as a neutral notice.
typedef AuthResult = ({String? error, String? info});
const _ok = (error: null, info: null);

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends Notifier<AuthState> {
  SupabaseClient? get _db => Backend.client;

  // Demo-mode accounts (used only when Supabase is not configured).
  final Map<String, ({String password, String role})> _demo = {
    demoAdminEmail: (password: demoAdminPassword, role: 'admin'),
    demoUserEmail: (password: demoUserPassword, role: 'user'),
  };

  @override
  AuthState build() {
    final db = _db;
    if (db == null) return const AuthState();
    final sub = db.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedOut) {
        state = const AuthState();
      } else if (e.session != null && !state.signedIn && !state.loadingRole) {
        _loadRole();
      }
    });
    ref.onDispose(sub.cancel);
    final user = db.auth.currentUser;
    if (user != null) {
      Future.microtask(_loadRole);
      return AuthState(email: user.email, loadingRole: true);
    }
    return const AuthState();
  }

  /// Role comes from the `profiles` table (default 'user').
  Future<void> _loadRole() async {
    final db = _db;
    final user = db?.auth.currentUser;
    if (db == null || user == null) return;
    state = AuthState(email: user.email, loadingRole: true);
    var role = 'user';
    try {
      final row = await db.from('profiles').select('role').eq('id', user.id).maybeSingle();
      if (row != null && row['role'] == 'admin') role = 'admin';
    } catch (_) {
      // Missing profiles table: treat as a normal user.
    }
    state = AuthState(email: user.email, role: role);
  }

  Future<AuthResult> signIn(String email, String password) async {
    try {
      final db = _db;
      if (db == null) {
        final acc = _demo[email.trim().toLowerCase()];
        if (acc == null || acc.password != password) {
          return (error: 'Incorrect email or password.', info: null);
        }
        state = AuthState(email: email.trim().toLowerCase(), role: acc.role);
        return _ok;
      }
      await db.auth.signInWithPassword(email: email.trim(), password: password);
      await _loadRole();
      return _ok;
    } on AuthException catch (e) {
      return (error: e.message, info: null);
    } catch (_) {
      return (error: 'Could not sign in. Check your connection.', info: null);
    }
  }

  Future<AuthResult> signUp(String email, String password) async {
    if (password.length < 6) return (error: 'Password must be at least 6 characters.', info: null);
    try {
      final db = _db;
      if (db == null) {
        final key = email.trim().toLowerCase();
        if (_demo.containsKey(key)) return (error: 'That email is already registered.', info: null);
        _demo[key] = (password: password, role: 'user');
        state = AuthState(email: key, role: 'user');
        return _ok;
      }
      final res = await db.auth.signUp(email: email.trim(), password: password);
      if (res.session == null) {
        return (error: null, info: 'Account created. Check your email to confirm, then sign in.');
      }
      await _loadRole();
      return _ok;
    } on AuthException catch (e) {
      return (error: e.message, info: null);
    } catch (_) {
      return (error: 'Could not sign up. Check your connection.', info: null);
    }
  }

  /// Google sign-in for visitors, through Supabase OAuth.
  Future<AuthResult> signInWithGoogle() async {
    final db = _db;
    if (db == null) {
      return (error: 'Google sign-in needs the Supabase connection (SUPABASE_ANON_KEY in .env).', info: null);
    }
    try {
      await db.auth.signInWithOAuth(
        OAuthProvider.google,
        // Web returns to the page it started on; mobile uses the app deep link.
        redirectTo: kIsWeb ? '${Uri.base.origin}/' : 'io.supabase.campusnavigator://login-callback/',
      );
      return _ok; // The auth listener loads the role when the redirect returns.
    } on AuthException catch (e) {
      return (error: e.message, info: null);
    } catch (_) {
      return (error: 'Google sign-in failed.', info: null);
    }
  }

  void continueAsGuest() => state = const AuthState(role: 'user', guest: true);

  Future<void> signOut() async {
    try {
      await _db?.auth.signOut();
    } catch (_) {}
    state = const AuthState();
  }
}
