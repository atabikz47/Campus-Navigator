import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Location ids the user recently navigated to, newest first.
/// Saved on the device so they survive restarts.
final recentProvider = NotifierProvider<RecentNotifier, List<String>>(RecentNotifier.new);

class RecentNotifier extends Notifier<List<String>> {
  static const _key = 'recent_destinations';
  static const _max = 5;

  @override
  List<String> build() {
    Future.microtask(_load);
    return const [];
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getStringList(_key) ?? const [];
    } catch (_) {
      // Storage unavailable: recents stay in memory only.
    }
  }

  Future<void> add(String locationId) async {
    state = [locationId, ...state.where((id) => id != locationId)].take(_max).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, state);
    } catch (_) {}
  }
}
