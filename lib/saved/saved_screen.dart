import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data/repo/card_repository.dart';
import '../search/ui/card_tile.dart';

/// The saved list as a decklist other sites import (Moxfield, Archidekt):
/// one `1 Name (SET) 123` line per saved printing, or `1 Name` without one.
String savedListText(Iterable<CardSummary> cards) => [
  for (final c in cards)
    switch ((c.setCode, c.collectorNumber)) {
      (final set?, final number?) =>
        '1 ${c.name} (${set.toUpperCase()}) $number',
      _ => '1 ${c.name}',
    },
].join('\n');

/// Cards the user bookmarked, newest first. Each tile has a ✕ to remove it;
/// the copy button puts the list on the clipboard as a decklist; Clear all
/// (with confirm) empties the list.
class SavedScreen extends ConsumerWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedCardsProvider);
    final cards = ref.watch(savedCardSummariesProvider);
    final columns = ref.watch(cardColumnsProvider);
    final loaded = cards.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved cards'),
        actions: [
          if (saved.isNotEmpty && loaded != null)
            IconButton(
              icon: const Icon(Icons.copy),
              tooltip: 'Copy list',
              onPressed: () => _copy(context, [
                for (final (entry, card) in loaded)
                  if (saved.contains(entry)) card,
              ]),
            ),
          if (saved.isNotEmpty)
            IconButton(
              // The bin glyph is drawn smaller within its box than the copy
              // glyph; enlarge it so the two read as the same size.
              icon: const Icon(Icons.delete_outline, size: 30),
              tooltip: 'Clear all',
              onPressed: () => _confirmClear(context, ref),
            ),
        ],
      ),
      body: saved.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No saved cards yet.\n\nTap the bookmark on a card page '
                  'to save it for later.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          // Removing a card re-runs the summaries query. Keep showing the
          // previous results meanwhile (minus anything just removed) so the
          // grid stays mounted and keeps its scroll position.
          : cards.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Failed to load: $e')),
              data: (items) {
                final visible = items
                    .where((e) => saved.contains(e.$1))
                    .toList();
                return GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate: cardGridDelegate(columns),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final (entry, card) = visible[i];
                    return CardTile(
                      key: ValueKey(entry),
                      card: card,
                      onRemove: () =>
                          ref.read(savedCardsProvider.notifier).remove(entry),
                    );
                  },
                );
              },
            ),
    );
  }

  Future<void> _copy(BuildContext context, List<CardSummary> cards) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: savedListText(cards)));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Copied ${cards.length} ${cards.length == 1 ? 'card' : 'cards'}',
          ),
        ),
      );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear saved cards?'),
        content: const Text('This removes every card from the saved list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref.read(savedCardsProvider.notifier).clear();
    }
  }
}
