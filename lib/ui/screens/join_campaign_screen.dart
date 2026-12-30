import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/net/campaign_client.dart';
import '../../data/net/discovery.dart';
import '../../data/rules/rules_providers.dart';
import '../../l10n/strings.dart';
import '../state/shared.dart';
import '../widgets/share_flow.dart';

/// Rejoindre une campagne partagée sur le réseau local (lot D, SPEC §6.4) :
/// campagne trouvée sur le réseau ou adresse saisie, code à 6 chiffres, bande
/// inscrite. Renvoie l'id de la campagne rejointe.
class JoinCampaignScreen extends ConsumerStatefulWidget {
  const JoinCampaignScreen({super.key});

  @override
  ConsumerState<JoinCampaignScreen> createState() => _JoinCampaignScreenState();
}

class _JoinCampaignScreenState extends ConsumerState<JoinCampaignScreen> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  StreamSubscription<List<FoundCampaign>>? _browse;
  List<FoundCampaign> _found = const [];
  String? _warbandId;
  bool _joining = false;

  @override
  void initState() {
    super.initState();
    _browse = ref
        .read(campaignDiscoveryProvider)
        .browse()
        .listen((list) => setState(() => _found = list), onError: (_) {});
  }

  @override
  void dispose() {
    _browse?.cancel();
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final free = (ref.watch(warbandListProvider).value ?? const []).where((w) => w.campaignId == null).toList();
    final theme = Theme.of(context);
    final ready = _address.text.trim().isNotEmpty && _code.text.trim().length == 6 && _warbandId != null;

    return Scaffold(
      appBar: AppBar(title: const Text(Strings.joinCampaign)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(Strings.foundCampaigns, style: theme.textTheme.titleMedium),
          if (_found.isEmpty)
            const ListTile(leading: Icon(Icons.wifi_find), title: Text(Strings.searchingCampaigns))
          else
            for (final c in _found)
              _Choice(
                selected: _address.text.trim() == c.address,
                title: c.name,
                subtitle: c.address,
                onTap: () => setState(() => _address.text = c.address),
              ),
          const Text(Strings.noCampaignFound),
          const SizedBox(height: 12),
          TextField(
            key: const Key('hostAddress'),
            controller: _address,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: Strings.hostAddress, hintText: Strings.hostAddressHint),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('shareCode'),
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: Strings.shareCode, helperText: Strings.shareCodeHint),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text(Strings.chooseYourWarband, style: theme.textTheme.titleMedium),
          if (free.isEmpty) const ListTile(title: Text(Strings.noFreeWarband)),
          for (final w in free)
            _Choice(
              selected: _warbandId == w.id,
              title: w.state.name,
              subtitle: catalog.warband(w.state.typeId)?.name ?? w.state.typeId,
              onTap: () => setState(() => _warbandId = w.id),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('joinButton'),
            icon: _joining
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.login),
            label: const Text(Strings.join),
            onPressed: !ready || _joining ? null : _join,
          ),
        ],
      ),
    );
  }

  Future<void> _join() async {
    if (!await ensurePlayerName(context, ref) || !mounted) return;
    setState(() => _joining = true);
    try {
      final id = await ref
          .read(sharedSyncProvider.notifier)
          .join(address: _address.text, code: _code.text, warbandId: _warbandId!);
      if (!mounted) return;
      showSnack(context, Strings.joined);
      Navigator.pop(context, id);
    } on CampaignNetError catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      showSnack(context, e.message);
    }
  }
}

/// Ligne à choix unique.
class _Choice extends StatelessWidget {
  const _Choice({required this.selected, required this.title, required this.subtitle, required this.onTap});
  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
    title: Text(title),
    subtitle: Text(subtitle),
    selected: selected,
    onTap: onTap,
  );
}
