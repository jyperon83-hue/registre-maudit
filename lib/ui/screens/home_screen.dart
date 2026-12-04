import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../widgets/disclaimer_banner.dart';
import 'campaign_list_screen.dart';
import 'warband_list_screen.dart';

/// Accueil : mes bandes (F01) et mes campagnes (F14), en bas de l'écran pour
/// rester à portée de pouce.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _tab, children: const [WarbandListScreen(), CampaignListScreen()]),
    bottomNavigationBar: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Mention obligatoire sur l'écran d'accueil (SPEC §7).
        const DisclaimerBanner(),
        NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.shield_outlined), label: Strings.warbandsTab),
            NavigationDestination(icon: Icon(Icons.map_outlined), label: Strings.campaigns),
          ],
        ),
      ],
    ),
  );
}
