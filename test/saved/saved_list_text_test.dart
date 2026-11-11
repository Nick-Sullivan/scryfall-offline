import 'package:flutter_test/flutter_test.dart';
import 'package:scryfall_app/data/repo/card_repository.dart';
import 'package:scryfall_app/saved/saved_screen.dart';

CardSummary _card(String name, {String? set, String? number}) => CardSummary(
  oracleId: name,
  name: name,
  manaCost: null,
  typeLine: '',
  imageSmall: null,
  imageNormal: null,
  setCode: set,
  collectorNumber: number,
);

void main() {
  test('savedListText: one decklist line per card, with its printing', () {
    expect(
      savedListText([
        _card('Lightning Bolt', set: 'm10', number: '146'),
        _card('Fire // Ice', set: 'mh2', number: '290'),
        _card('No Prints'),
      ]),
      '1 Lightning Bolt (M10) 146\n'
      '1 Fire // Ice (MH2) 290\n'
      '1 No Prints',
    );
  });
}
