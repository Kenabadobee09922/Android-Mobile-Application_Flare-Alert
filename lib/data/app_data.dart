// lib/app_data.dart

import 'package:flutter/material.dart';

class AppData {
  // This ValueNotifier holds the current index for your bottom navigation bar.
  // We initialize it to 0, which is typically the home screen.
  static final ValueNotifier<int> navBarCurrentIndexNotifier = ValueNotifier<int>(0);

  // This ValueNotifier holds the current index for your onboarding screens.
  // We initialize it to 0, which is the first onboarding screen.
  static final ValueNotifier<int> onboardingCurrentIndexNotifier = ValueNotifier<int>(0);
}