import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'relay_protocol.dart';

enum DeliveryStage { pending, relayed, delivered }

class Incident {
  Incident.fromRow(Map<String, Object?> row, {this.updates = const []})
    : id = row['id']! as String,
      createdAt = row['created_at']! as int,
      incoming = row['incoming'] == 1,
      sender = PublicIdentity.fromJson(jsonDecode(row['sender']! as String)),
      team = row['team'] == null
          ? null
          : PublicIdentity.fromJson(jsonDecode(row['team']! as String)),
      location = LocationFix.decode(jsonDecode(row['location']! as String)),
      delivery = DeliveryStage.values[row['delivery']! as int],
      rescueStage = RescueStage.values[row['rescue_stage']! as int],
      acknowledgementId = row['ack_id'] as String?;

  final String id;
  final int createdAt;
  final bool incoming;
  final PublicIdentity sender;
  final PublicIdentity? team;
  final LocationFix? location;
  final DeliveryStage delivery;
  final RescueStage rescueStage;
  final List<RescueUpdate> updates;
  final String? acknowledgementId;
  bool get acknowledged => rescueStage.index >= RescueStage.acknowledged.index;
  bool get expired =>
      DateTime.now().millisecondsSinceEpoch >
      createdAt + relayLifetime.inMilliseconds;
}

class RescueUpdate {
  RescueUpdate.fromRow(Map<String, Object?> row)
    : id = row['id']! as String,
      stage = RescueStage.values[row['stage']! as int],
      reportedAt = row['reported_at'] as int?,
      recordedAt = row['recorded_at'] as int?;

  final String id;
  final RescueStage stage;
  final int? reportedAt;
  final int? recordedAt;
}

class StoredEnvelope {
  StoredEnvelope.fromRow(Map<String, Object?> row)
    : envelope = RelayEnvelope.fromJson(jsonDecode(row['json']! as String)),
      remaining = row['remaining']! as int;
  final RelayEnvelope envelope;
  final int remaining;
}

class RelayStore {
  RelayStore._(this.database);
  final Database database;

  static Future<RelayStore> open({
    DatabaseFactory? factory,
    String? file,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final location =
        file ??
        p.join(await selectedFactory.getDatabasesPath(), 'rescue-relay.db');
    final db = await selectedFactory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 2,
        singleInstance: false,
        onConfigure: (db) async {
          await db.rawQuery('PRAGMA busy_timeout = 5000');
          await db.rawQuery('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await db.execute('''CREATE TABLE settings (
            key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL
          )''');
          await db.execute('''CREATE TABLE incidents (
            id TEXT PRIMARY KEY NOT NULL,
            created_at INTEGER NOT NULL,
            incoming INTEGER NOT NULL,
            sender TEXT NOT NULL,
            team TEXT,
            location TEXT NOT NULL,
            delivery INTEGER NOT NULL DEFAULT 0,
            ack_id TEXT,
            rescue_stage INTEGER NOT NULL DEFAULT 0
          )''');
          await db.execute('''CREATE TABLE envelopes (
            id TEXT PRIMARY KEY NOT NULL,
            json TEXT NOT NULL,
            remaining INTEGER NOT NULL,
            expires_at INTEGER NOT NULL,
            recipient_id TEXT NOT NULL
          )''');
          await db.execute('''CREATE TABLE peer_receipts (
            peer TEXT NOT NULL,
            id TEXT NOT NULL REFERENCES envelopes(id) ON DELETE CASCADE,
            PRIMARY KEY (peer, id)
          )''');
          await db.execute(
            'CREATE INDEX envelope_expiry ON envelopes(expires_at)',
          );
          await _createUpdates(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'ALTER TABLE incidents ADD COLUMN rescue_stage INTEGER NOT NULL DEFAULT 0',
            );
            await db.execute(
              'ALTER TABLE envelopes ADD COLUMN recipient_id TEXT',
            );
            await _createUpdates(db);
            for (final row in await db.query('envelopes')) {
              final envelope = StoredEnvelope.fromRow(row).envelope;
              await db.update(
                'envelopes',
                {'recipient_id': envelope.recipient},
                where: 'id = ?',
                whereArgs: [envelope.id],
              );
            }
            await db.rawUpdate(
              'UPDATE incidents SET rescue_stage = ? WHERE ack_id IS NOT NULL',
              [RescueStage.acknowledged.index],
            );
            for (final row in await db.query(
              'incidents',
              where: 'ack_id IS NOT NULL',
            )) {
              final acknowledgementId = row['ack_id'] as String;
              final envelopes = await db.query(
                'envelopes',
                where: 'id = ?',
                whereArgs: [acknowledgementId],
              );
              final envelope = envelopes.isEmpty
                  ? null
                  : StoredEnvelope.fromRow(envelopes.single).envelope;
              await db.insert('rescue_updates', {
                'id': acknowledgementId,
                'sos_id': row['id'],
                'stage': RescueStage.acknowledged.index,
                'reported_at': envelope?.createdAt,
                'recorded_at': null,
                'envelope_json': envelope == null
                    ? null
                    : jsonEncode(envelope.toJson()),
              });
            }
          }
        },
      ),
    );
    return RelayStore._(db);
  }

  static Future<void> _createUpdates(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE rescue_updates (
      id TEXT PRIMARY KEY NOT NULL,
      sos_id TEXT NOT NULL REFERENCES incidents(id),
      stage INTEGER NOT NULL,
      reported_at INTEGER,
      recorded_at INTEGER,
      envelope_json TEXT
    )''');
    await db.execute(
      'CREATE INDEX rescue_updates_incident ON rescue_updates(sos_id, stage)',
    );
  }

  Future<String?> setting(String key) async {
    final rows = await database.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await database.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await database.insert('settings', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<List<Incident>> incidents() async => database.transaction((tx) async {
    final rows = await tx.query('incidents', orderBy: 'created_at DESC, id');
    final updates = <String, List<RescueUpdate>>{};
    for (final row in await tx.query(
      'rescue_updates',
      orderBy: 'stage, reported_at, id',
    )) {
      (updates[row['sos_id'] as String] ??= []).add(RescueUpdate.fromRow(row));
    }
    return rows
        .map(
          (row) => Incident.fromRow(
            row,
            updates: List.unmodifiable(
              updates[row['id']] ?? const <RescueUpdate>[],
            ),
          ),
        )
        .toList(growable: false);
  });

  Future<Incident?> findIncident(DatabaseExecutor db, String id) async {
    final rows = await db.query('incidents', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Incident.fromRow(rows.first);
  }

  Future<void> insertIncident(
    DatabaseExecutor db, {
    required String id,
    required int createdAt,
    required bool incoming,
    required PublicIdentity sender,
    required PublicIdentity? team,
    required LocationFix? location,
  }) async {
    await db.insert('incidents', {
      'id': id,
      'created_at': createdAt,
      'incoming': incoming ? 1 : 0,
      'sender': jsonEncode(sender.toJson()),
      if (team != null) 'team': jsonEncode(team.toJson()),
      'location': jsonEncode(location?.toJson()),
      'delivery': incoming
          ? DeliveryStage.delivered.index
          : DeliveryStage.pending.index,
    });
  }

  Future<bool> saveEnvelope(
    DatabaseExecutor db,
    RelayEnvelope envelope,
    int remaining,
    int now,
  ) async {
    final encoded = jsonEncode(envelope.toJson());
    final rows = await db.query(
      'envelopes',
      where: 'id = ?',
      whereArgs: [envelope.id],
    );
    if (rows.isNotEmpty) {
      if (rows.first['json'] != encoded) {
        throw const FormatException('Message ID collision');
      }
      // A later duplicate may have taken a shorter route. Preserve the
      // remaining useful hop budget without creating a second incident.
      if (remaining > (rows.first['remaining'] as int)) {
        await db.update(
          'envelopes',
          {'remaining': remaining},
          where: 'id = ?',
          whereArgs: [envelope.id],
        );
      }
      return false;
    }
    await db.delete('envelopes', where: 'expires_at <= ?', whereArgs: [now]);
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM envelopes'),
    )!;
    if (count >= 2048) throw StateError('Relay storage limit reached');
    await db.insert('envelopes', {
      'id': envelope.id,
      'json': encoded,
      'remaining': remaining,
      'expires_at': envelope.expiresAt,
      'recipient_id': envelope.recipient,
    });
    return true;
  }

  Future<void> markPeer(DatabaseExecutor db, String peer, String id) async {
    await db.insert('peer_receipts', {
      'peer': peer,
      'id': id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> advanceDelivery(
    DatabaseExecutor db,
    String id,
    DeliveryStage stage,
  ) async {
    await db.rawUpdate(
      'UPDATE incidents SET delivery = ? WHERE id = ? AND delivery < ?',
      [stage.index, id, stage.index],
    );
  }

  /// Record every distinct verified update, including a late earlier stage.
  /// The materialized current stage can only advance.
  Future<void> recordRescueUpdate(
    DatabaseExecutor db,
    RelayEnvelope envelope,
    RescueStage stage,
    int now,
  ) async {
    final encoded = jsonEncode(envelope.toJson());
    final existing = await db.query(
      'rescue_updates',
      where: 'id = ?',
      whereArgs: [envelope.id],
    );
    if (existing.isNotEmpty) {
      final row = existing.single;
      if (row['sos_id'] != envelope.sosId ||
          row['stage'] != stage.index ||
          (row['envelope_json'] != null && row['envelope_json'] != encoded)) {
        throw const FormatException('Rescue update ID collision');
      }
      return;
    }
    await db.insert('rescue_updates', {
      'id': envelope.id,
      'sos_id': envelope.sosId,
      'stage': stage.index,
      'reported_at': envelope.createdAt,
      'recorded_at': now,
      'envelope_json': encoded,
    });
    await db.rawUpdate(
      'UPDATE incidents SET rescue_stage = ? WHERE id = ? AND rescue_stage < ?',
      [stage.index, envelope.sosId, stage.index],
    );
    if (stage == RescueStage.acknowledged) {
      await db.update(
        'incidents',
        {'ack_id': envelope.id},
        where: 'id = ? AND ack_id IS NULL',
        whereArgs: [envelope.sosId],
      );
    }
  }

  Future<List<StoredEnvelope>> pendingFor(String peer, int now) async {
    final rows = await database.rawQuery(
      '''
      SELECT e.* FROM envelopes e
      WHERE e.remaining > 0 AND e.expires_at > ?
      AND NOT EXISTS (
        SELECT 1 FROM peer_receipts r WHERE r.id = e.id AND r.peer = ?
      )
      ORDER BY CASE WHEN substr(e.recipient_id, 1, length(?)) = ? THEN 0 ELSE 1 END,
        e.rowid LIMIT 32
    ''',
      [now, peer, peer, peer],
    );
    return rows.map(StoredEnvelope.fromRow).toList(growable: false);
  }

  Future<int> activeEnvelopeCount(int now) async =>
      Sqflite.firstIntValue(
        await database.rawQuery(
          'SELECT COUNT(*) FROM envelopes WHERE expires_at > ?',
          [now],
        ),
      ) ??
      0;

  Future<void> close() => database.close();
}
