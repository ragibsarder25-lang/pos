import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../models/pharmacy_models.dart';

class SyncResult {
  final int syncedCount;
  final int failedCount;
  final String message;

  const SyncResult({
    required this.syncedCount,
    required this.failedCount,
    required this.message,
  });
}

class SyncService {
  static const _endpointPrefKey = 'pharmacare_sync_endpoint';
  static const _lastSyncPrefKey = 'pharmacare_last_sync_at';

  final Connectivity _connectivity = Connectivity();
  final Uuid _uuid = const Uuid();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  bool isOnline = false;
  String syncEndpoint = '';
  String? lastSyncAt;

  Future<void> init({required void Function(bool online) onStatusChanged}) async {
    final prefs = await SharedPreferences.getInstance();
    syncEndpoint = prefs.getString(_endpointPrefKey) ?? '';
    lastSyncAt = prefs.getString(_lastSyncPrefKey);

    final initial = await _connectivity.checkConnectivity();
    isOnline = _hasNetwork(initial);
    onStatusChanged(isOnline);

    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      final online = _hasNetwork(results);
      if (online != isOnline) {
        isOnline = online;
        onStatusChanged(online);
      }
    });
  }

  bool _hasNetwork(List<ConnectivityResult> results) {
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }

  Future<void> setSyncEndpoint(String url) async {
    syncEndpoint = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_endpointPrefKey, syncEndpoint);
  }

  Future<void> enqueue(
    DatabaseExecutor db, {
    required String entity,
    required String recordId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    await db.insert('sync_queue', {
      'id': _uuid.v4(),
      'entity': entity,
      'record_id': recordId,
      'operation': operation,
      'payload_json': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
      'synced': 0,
      'retry_count': 0,
      'last_error': null,
    });
  }

  Future<SyncResult> syncPending(Database db) async {
    final check = await _connectivity.checkConnectivity();
    isOnline = _hasNetwork(check);
    if (!isOnline) {
      return const SyncResult(
        syncedCount: 0,
        failedCount: 0,
        message: 'Offline mode: Changes safely stored in local SQLite queue.',
      );
    }

    final rows = await db.query(
      'sync_queue',
      where: 'synced = 0',
      orderBy: 'created_at ASC',
      limit: 100,
    );

    if (rows.isEmpty) {
      return const SyncResult(
        syncedCount: 0,
        failedCount: 0,
        message: 'Everything is already synced.',
      );
    }

    int synced = 0;
    int failed = 0;

    for (final row in rows) {
      final item = SyncQueueItem.fromMap(row);
      try {
        if (syncEndpoint.isNotEmpty) {
          final resp = await http
              .post(
                Uri.parse(syncEndpoint),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'id': item.id,
                  'entity': item.entity,
                  'record_id': item.recordId,
                  'operation': item.operation,
                  'payload': jsonDecode(item.payloadJson),
                  'created_at': item.createdAt,
                }),
              )
              .timeout(const Duration(seconds: 8));

          if (resp.statusCode < 200 || resp.statusCode >= 300) {
            throw Exception('HTTP ${resp.statusCode}');
          }
        } else {
          // Local Cloud-Bridge simulation when no custom REST endpoint is configured
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }

        await db.update(
          'sync_queue',
          {'synced': 1, 'last_error': null},
          where: 'id = ?',
          whereArgs: [item.id],
        );
        synced++;
      } catch (e) {
        failed++;
        await db.update(
          'sync_queue',
          {
            'retry_count': item.retryCount + 1,
            'last_error': e.toString(),
          },
          where: 'id = ?',
          whereArgs: [item.id],
        );
      }
    }

    lastSyncAt = DateTime.now().toIso8601String();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSyncPrefKey, lastSyncAt!);

    final modeNote = syncEndpoint.isEmpty
        ? ' (Local Cloud-Mock mode; set API URL in Settings for live server)'
        : '';
    return SyncResult(
      syncedCount: synced,
      failedCount: failed,
      message: 'Synced $synced record(s)${failed > 0 ? ', $failed failed' : ''}.$modeNote',
    );
  }

  void dispose() {
    _subscription?.cancel();
  }
}
