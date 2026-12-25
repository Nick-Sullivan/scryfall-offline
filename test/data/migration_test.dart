import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scryfall_app/data/db/database.dart';
import 'package:scryfall_app/data/repo/card_repository.dart';
import 'package:scryfall_app/data/sync/bulk_line_decoder.dart';
import 'package:scryfall_app/data/sync/ingestor.dart';
import 'package:scryfall_app/search/compiler/sql_compiler.dart';
import 'package:scryfall_app/search/parser/grammar.dart';

import '../helpers/test_db.dart';

void main() {
  configureSqliteForTests();

  test('a v2 database keeps its cards and can sort by reveal', () async {
    final tmp = Directory.systemTemp.createTempSync('migration_test');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final file = File(p.join(tmp.path, 'cards.db'));

    // Rebuild the v2 shape: the same tables without cards.reveal_rank.
    final old = AppDatabase.local(file: file);
    final ingestor = Ingestor(old);
    await ingestor.ingestCards(
      File('test/fixtures/cards_fixture.jsonl')
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .transform(const BulkLineDecoder()),
    );
    await ingestor.finalize();
    await old.customStatement('ALTER TABLE cards DROP COLUMN reveal_rank');
    await old.customStatement('PRAGMA user_version = 2');
    await old.close();

    final db = AppDatabase.local(file: file);
    addTearDown(db.close);
    Future<List<String>> search(String query) async => [
      for (final c in await CardRepository(db).searchRows(
        SqlCompiler.compile(ScryfallQueryParser.parse(query)),
        limit: 100,
        offset: 0,
      ))
        c.name,
    ];
    final byReveal = await search('order:spoiled');
    expect(byReveal, hasLength(16));
    expect(byReveal, await search('order:released'));
  });
}
