import 'package:flutter/material.dart';

import '../services/casino_data_repository.dart';
import '../services/casino_repository.dart';
import '../theme/app_theme.dart';
import 'admin_casino_dashboard_screen.dart';
import 'admin_casino_data_screen.dart';

/// Admin : bookmakers de la section Casino (VIP), leurs jeux, et pour chaque
/// jeu ses données observées et son moteur mathématique.
class AdminCasinoScreen extends StatelessWidget {
  const AdminCasinoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CasinoBookmaker>>(
      stream: casinoRepository.bookmakers(),
      builder: (context, snapshot) {
        final list = snapshot.data;
        return Scaffold(
          backgroundColor: AppColors.screenBackground,
          appBar: AppBar(
            title: Text('Gérer le Casino', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
            backgroundColor: AppColors.screenBackground,
            elevation: 0,
            actions: [
              IconButton(
                tooltip: 'Tableau de bord des jeux',
                icon: const Icon(Icons.dashboard_rounded),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminCasinoDashboardScreen())),
              ),
              IconButton(
                tooltip: 'Analyses et performances',
                icon: const Icon(Icons.query_stats_rounded),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminCasinoAnalysesScreen())),
              ),
            ],
          ),
          floatingActionButton: list == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () async {
                    final b = await _editBookmaker(context, CasinoBookmaker(name: ''));
                    if (b != null && context.mounted) await _save(context, [...list, b]);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Bookmaker'),
                ),
          body: list == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
              ? const Center(child: Text('Ajoutez votre premier bookmaker (bouton en bas).'))
              : ReorderableListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  onReorderItem: (from, to) {
                    final copy = [...list];
                    final item = copy.removeAt(from);
                    copy.insert(to, item);
                    _save(context, copy);
                  },
                  children: [
                    for (var i = 0; i < list.length; i++)
                      Card(
                        key: ValueKey('${list[i].name}-$i'),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: list[i].background,
                            child: const Icon(Icons.casino_rounded, color: Colors.white, size: 18),
                          ),
                          title: Text(list[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            '${list[i].games.length} jeux'
                            '${list[i].promoCode.isEmpty ? '' : ' • code ${list[i].promoCode}'}',
                          ),
                          onTap: () =>
                              Navigator.of(context)
                                  .push(MaterialPageRoute(builder: (_) => _AdminGamesScreen(index: i))),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'edit') {
                                final b = await _editBookmaker(context, list[i]);
                                if (b != null) {
                                  final copy = [...list]..[i] = b;
                                  if (context.mounted) await _save(context, copy);
                                }
                              } else if (action == 'delete') {
                                if (await _confirm(context, 'Supprimer ${list[i].name} et ses jeux ?')) {
                                  if (context.mounted) await _save(context, [...list]..removeAt(i));
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Modifier')),
                              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

Future<void> _save(BuildContext context, List<CasinoBookmaker> list) async {
  try {
    await casinoRepository.save(list);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement refusé : $e')));
    }
  }
}

Future<bool> _confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    ) ==
    true;

Future<CasinoBookmaker?> _editBookmaker(BuildContext context, CasinoBookmaker b) async {
  final name = TextEditingController(text: b.name);
  final logo = TextEditingController(text: b.logo);
  final color = TextEditingController(text: b.color);
  final link = TextEditingController(text: b.link);
  final code = TextEditingController(text: b.promoCode);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(b.name.isEmpty ? 'Nouveau bookmaker' : b.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nom (ex. 1win)'),
            ),
            TextField(
              controller: logo,
              decoration: const InputDecoration(labelText: 'Logo (lien https)'),
            ),
            TextField(
              controller: color,
              decoration: const InputDecoration(labelText: 'Couleur de fond (ex. #1E2A4A)'),
            ),
            TextField(
              controller: link,
              decoration: const InputDecoration(labelText: "Lien d'inscription / affiliation"),
            ),
            TextField(
              controller: code,
              decoration: const InputDecoration(labelText: 'Code promo'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  return CasinoBookmaker(
    name: name.text.trim(),
    logo: logo.text.trim(),
    color: color.text.trim().isEmpty ? '#1A1A2E' : color.text.trim(),
    link: link.text.trim(),
    promoCode: code.text.trim(),
    games: b.games,
  );
}

/// Jeux d'un bookmaker ; l'icône graphique ouvre données, réglages et analyse.
class _AdminGamesScreen extends StatelessWidget {
  final int index;

  const _AdminGamesScreen({required this.index});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CasinoBookmaker>>(
      stream: casinoRepository.bookmakers(),
      builder: (context, snapshot) {
        final list = snapshot.data;
        final b = (list != null && index < list.length) ? list[index] : null;
        return Scaffold(
          backgroundColor: AppColors.screenBackground,
          appBar: AppBar(
            title: Text(b == null ? 'Jeux' : 'Jeux ${b.name}', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
            backgroundColor: AppColors.screenBackground,
            elevation: 0,
          ),
          floatingActionButton: b == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () async {
                    final g = await _editGame(context, CasinoGame(name: ''));
                    if (g == null) return;
                    b.games.add(g);
                    if (context.mounted) await _save(context, list!);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Jeu'),
                ),
          body: b == null
              ? const Center(child: CircularProgressIndicator())
              : b.games.isEmpty
              ? const Center(child: Text('Ajoutez les jeux de ce bookmaker (bouton en bas).'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    for (var i = 0; i < b.games.length; i++)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 40,
                              height: 54,
                              child: b.games[i].image.isEmpty
                                  ? Container(color: const Color(0xFF1E1B4B))
                                  : Image.network(
                                      b.games[i].image,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(color: const Color(0xFF1E1B4B)),
                                    ),
                            ),
                          ),
                          title: Text(b.games[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(switch (defaultEngineFor(b.games[i].name)) {
                            CasinoEngine.crash => 'Moteur Crash',
                            CasinoEngine.apple => 'Moteur grille (Apple of Fortune)',
                            CasinoEngine.mines => 'Moteur Mines',
                            CasinoEngine.odds => 'Moteur à tirage unique (Dice, Coinflip, Double, Thimbles)',
                            CasinoEngine.none => 'Pas de moteur par défaut',
                          }),
                          onTap: () async {
                            final g = await _editGame(context, b.games[i]);
                            if (g == null) return;
                            b.games[i] = g;
                            if (context.mounted) await _save(context, list!);
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Données et analyse',
                                icon: const Icon(Icons.query_stats_rounded, color: Color(0xFF7C4DFF)),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => AdminCasinoDataScreen(bookmaker: b, game: b.games[i]),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  if (!await _confirm(context, 'Supprimer ${b.games[i].name} ?')) return;
                                  b.games.removeAt(i);
                                  if (context.mounted) await _save(context, list!);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

Future<CasinoGame?> _editGame(BuildContext context, CasinoGame g) async {
  final name = TextEditingController(text: g.name);
  final image = TextEditingController(text: g.image);
  final link = TextEditingController(text: g.link);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(g.name.isEmpty ? 'Nouveau jeu' : g.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nom (ex. Aviator)'),
            ),
            TextField(
              controller: image,
              decoration: const InputDecoration(labelText: 'Image du jeu (lien https)'),
            ),
            TextField(
              controller: link,
              decoration: const InputDecoration(labelText: 'Lien du jeu (facultatif)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  // L'ancien texte « prédiction » n'est plus affiché : l'analyse mathématique le remplace.
  return CasinoGame(
    name: name.text.trim(),
    image: image.text.trim(),
    link: link.text.trim(),
    prediction: g.prediction,
    updatedAt: g.updatedAt,
  );
}
