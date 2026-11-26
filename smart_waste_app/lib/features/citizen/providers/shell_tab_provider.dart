// This remembers which tab is open, so any screen can switch tabs (for example, the "My Reports" shortcut on Home).

import 'package:flutter_riverpod/flutter_riverpod.dart';

class ShellTabNotifier extends Notifier<int> {
  @override
  int build() => 0; // 0 = Home, 1 = My Reports, 2 = Map

  void select(int index) => state = index;
}

final shellTabProvider =
NotifierProvider<ShellTabNotifier, int>(ShellTabNotifier.new);