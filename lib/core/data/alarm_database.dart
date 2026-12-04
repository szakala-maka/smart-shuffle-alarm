import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'alarm_database.g.dart';

/// Versioned documents retain domain JSON without coupling it to SQLite types.
/// Each collection is independently addressable; transactions cover event replay
/// and the plan's outbox. Native ring-time storage belongs to the platform.
class Documents extends Table {
  TextColumn get collection => text()();
  TextColumn get id => text()();
  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => {collection, id};
}

@DriftDatabase(tables: [Documents])
class AlarmDatabase extends _$AlarmDatabase {
  AlarmDatabase(super.executor);

  factory AlarmDatabase.open() => AlarmDatabase(
    LazyDatabase(() async {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      return NativeDatabase.createInBackground(
        File(p.join(directory.path, 'smart_shuffle.sqlite')),
      );
    }),
  );

  @override
  int get schemaVersion => 1;

  Future<List<Map<String, dynamic>>> list(String collection) async {
    final rows =
        await (select(documents)
              ..where((d) => d.collection.equals(collection))
              ..orderBy([(d) => OrderingTerm.asc(d.id)]))
            .get();
    return rows
        .map((row) => jsonDecode(row.payload) as Map<String, dynamic>)
        .toList();
  }

  Future<Map<String, dynamic>?> read(String collection, String id) async {
    final row =
        await (select(documents)
              ..where((d) => d.collection.equals(collection) & d.id.equals(id)))
            .getSingleOrNull();
    return row == null ? null : jsonDecode(row.payload) as Map<String, dynamic>;
  }

  Future<void> put(
    String collection,
    String id,
    Map<String, dynamic> value,
  ) async {
    await into(documents).insertOnConflictUpdate(
      DocumentsCompanion.insert(
        collection: collection,
        id: id,
        payload: jsonEncode(value),
      ),
    );
  }

  Future<void> remove(String collection, String id) async {
    await (delete(
      documents,
    )..where((d) => d.collection.equals(collection) & d.id.equals(id))).go();
  }

  Future<void> clear(String collection) async {
    await (delete(
      documents,
    )..where((d) => d.collection.equals(collection))).go();
  }
}
