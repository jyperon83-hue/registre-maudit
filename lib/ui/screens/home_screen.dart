import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/settings.dart';
import '../widgets/backup_flow.dart';
import '../widgets/disclaimer_banner.dart';
import 'about_screen.dart';
import 'campaign_list_screen.dart';
import 'create_warband_screen.dart';
import 'free_games_screen.dart';
import 'game_screen.dart';
import 'warband_list_screen.dart';
import 'warband_screen.dart';

/// Écran principal : accueil, mes bandes (F01) et mes campagnes (F14), en bas
/// de l'écran pour rester à portée de pouce.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _tab,
      children: [
        WelcomeScreen(onTab: (i) => setState(() => _tab = i)),
        const WarbandListScreen(),
        const CampaignListScreen(),
      ],
    ),
    bottomNavigationBar: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Mention obligatoire sur l'écran d'accueil (SPEC §7).
        const DisclaimerBanner(),
        NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: Strings.homeTab),
            NavigationDestination(icon: Icon(Icons.shield_outlined), label: Strings.warbandsTab),
            NavigationDestination(icon: Icon(Icons.map_outlined), label: Strings.campaigns),
          ],
        ),
      ],
    ),
  );
}

/// Accueil (retours de test du 30/12/2026) : titre, raccourci « Reprendre »
/// (partie en cours ou dernière bande ouverte), accès rapides et thème.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key, required this.onTab});

  /// Passe à l'onglet [int] (1 : bandes, 2 : campagnes).
  final void Function(int) onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final warbands = ref.watch(warbandListProvider).value ?? const [];
    final campaigns = ref.watch(campaignListProvider).value ?? const [];
    final games = ref.watch(allGamesProvider).value ?? const [];
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final open = games.where((g) => g.closedAt == null).firstOrNull;
    final openCampaign = open == null
        ? null
        : campaigns.where((c) => c.campaign.id == open.campaignId).firstOrNull?.campaign;
    final last = warbands.where((w) => w.id == settings.lastWarbandId).firstOrNull;

    Widget action(IconData icon, String label, VoidCallback onPressed) => SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          alignment: Alignment.centerLeft,
        ),
        icon: Icon(icon),
        label: Text(label),
        onPressed: onPressed,
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Icon(Icons.menu_book_outlined, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              Strings.appTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(Strings.homeTagline, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 28),
            // Raccourci : la partie en cours d'abord, sinon la dernière bande.
            if (open != null && openCampaign != null)
              _ResumeCard(
                title: Strings.resumeGame(openCampaign.name, open.number),
                icon: Icons.sports_kabaddi_outlined,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => GameScreen(campaignId: open.campaignId, gameId: open.id),
                  ),
                ),
              )
            else if (last != null)
              _ResumeCard(
                title: last.state.name,
                icon: Icons.shield_outlined,
                onTap: () =>
                    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: last.id))),
              ),
            const SizedBox(height: 12),
            action(Icons.shield_outlined, Strings.myWarbands, () => onTab(1)),
            const SizedBox(height: 8),
            action(Icons.add, Strings.newWarband, () async {
              final id = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const CreateWarbandScreen()),
              );
              if (id != null && context.mounted) {
                await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: id)));
              }
            }),
            const SizedBox(height: 8),
            action(Icons.map_outlined, Strings.campaigns, () => onTab(2)),
            const SizedBox(height: 8),
            action(Icons.handshake_outlined, Strings.freeGames, () async {
              final chosen = await showDialog<({String id, String name})>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text(Strings.chooseWarband),
                  children: [
                    if (warbands.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text(Strings.noWarband)),
                    for (final w in warbands)
                      ListTile(
                        title: Text(w.state.name),
                        onTap: () => Navigator.pop(context, (id: w.id, name: w.state.name)),
                      ),
                  ],
                ),
              );
              if (chosen != null && context.mounted) {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => FreeGamesScreen(warbandId: chosen.id, warbandName: chosen.name),
                  ),
                );
              }
            }),
            const SizedBox(height: 8),
            action(Icons.file_open_outlined, Strings.importFile, () => importBackup(context, ref)),
            const SizedBox(height: 28),
            Text(Strings.theme, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.dark, label: Text(Strings.themeDark), icon: Icon(Icons.dark_mode)),
                ButtonSegment(value: ThemeMode.light, label: Text(Strings.themeLight), icon: Icon(Icons.light_mode)),
              ],
              selected: {settings.themeMode == ThemeMode.light ? ThemeMode.light : ThemeMode.dark},
              onSelectionChanged: (s) => ref.read(settingsProvider.notifier).setThemeMode(s.single),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              icon: const Icon(Icons.info_outline),
              label: const Text(Strings.about),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AboutScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.title, required this.icon, required this.onTap});

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.primaryContainer,
      child: ListTile(
        leading: Icon(icon, color: scheme.onPrimaryContainer),
        title: Text(Strings.resume, style: TextStyle(color: scheme.onPrimaryContainer)),
        subtitle: Text(title, style: TextStyle(color: scheme.onPrimaryContainer)),
        trailing: Icon(Icons.play_arrow, color: scheme.onPrimaryContainer),
        onTap: onTap,
      ),
    );
  }
}
