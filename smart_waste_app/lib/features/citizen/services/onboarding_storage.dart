// Remembering the Intro

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingStorage {
  static const _key = 'onboarding_done';

  /// The app listens to this to decide whether to show the intro.
  static final ValueNotifier<bool> done = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      done.value = prefs.getBool(_key) ?? false;
    } catch (_) {
      // If storage fails, never trap the citizen on the intro screens
      done.value = true;
    }
  }

  static Future<void> markDone() async {
    done.value = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {}
  }
}