// --- MODIFIED: navbar_widget.dart ---

import 'package:flare_new/data/notifiers.dart';
import 'package:flutter/material.dart';

class NavbarWidget extends StatelessWidget {
  // --- ADDED: Accept a list of destinations ---
  final List<NavigationDestination> destinations;
  
  const NavbarWidget({
    super.key,
    required this.destinations, // Make it required
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: selectedPageNotifier,
      builder: (context, selectedPages, child) {
        return NavigationBar(
          selectedIndex: selectedPages,
          onDestinationSelected: (int value) {
            selectedPageNotifier.value = value;
          },
          // --- MODIFIED: Use the destinations list passed from the parent ---
          destinations: destinations,
        );
      },
    );
  }
}