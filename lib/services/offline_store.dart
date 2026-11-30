import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

import '../models.dart';

/// Persistencia privada del dispositivo para datos consultables y denuncias
/// que todavía no han sido aceptadas por el backend.
class OfflineStore {
  OfflineStore._();
  static final OfflineStore instance = OfflineStore._();

  File? _stateFile;
  Map<String, dynamic> _state = {'pending': <dynamic>[], 'cache': <String, dynamic>{}};
  Future<void> _writeQueue = Future<void>.value();

  Future<void> initialize() async {
    if (_stateFile != null) return;
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/denupe_offline');
    await directory.create(recursive: true);
    _stateFile = File('${directory.path}/state.json');
    if (await _stateFile!.exists()) {
      try {
        final decoded = jsonDecode(await _stateFile!.readAsString());
        if (decoded is Map<String, dynamic>) {
          _state = decoded;
          _state.putIfAbsent('pending', () => <dynamic>[]);
          _state.putIfAbsent('cache', () => <String, dynamic>{});
        }
      } catch (_) {
        // Un archivo incompleto no debe impedir abrir la aplicación.
        _state = {'pending': <dynamic>[], 'cache': <String, dynamic>{}};
      }
    }
    // Si Android cerró la app durante un envío, no dejar el registro bloqueado
    // indefinidamente en "syncing": el UUID permite reintentar sin duplicar.
    var recovered = false;
    for (final value in (_state['pending'] as List? ?? const [])) {
      if (value is Map && value['sync_state'] == 'syncing') {
        value['sync_state'] = 'pending';
        value['last_error'] = 'El envío anterior se interrumpió. Puedes reintentarlo.';
        recovered = true;
      }
    }
    if (recovered) await _persist();
  }

  Future<void> _persist() async {
    await initialize();
    final snapshot = jsonEncode(_state);
    _writeQueue = _writeQueue.then((_) async {
      final temporary = File('${_stateFile!.path}.tmp');
      await temporary.writeAsString(snapshot, flush: true);
      await temporary.rename(_stateFile!.path);
    });
    await _writeQueue;
  }

  Map<String, dynamic> get _cache =>
      Map<String, dynamic>.from(_state['cache'] as Map? ?? const {});

  Future<void> cacheComplaints(String userId, List<Complaint> complaints) async {
    await initialize();
    final cache = _cache;
    cache['complaints:$userId'] = complaints.map(_complaintToJson).toList();
    _state['cache'] = cache;
    await _persist();
  }

  List<Complaint> cachedComplaints(String userId) {
    final cache = _cache;
    final rows = cache['complaints:$userId'] as List? ?? const [];
    return rows.map((row) => Complaint.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  Complaint? cachedComplaint(String userId, String id) {
    for (final item in cachedComplaints(userId)) {
      if (item.id == id) return item;
    }
    for (final pending in pendingFor(userId)) {
      if (pending['id'] == id) return Complaint.fromJson(pending);
    }
    return null;
  }

  Future<void> cacheHistory(String complaintId, List<StatusHistory> history) async {
    await initialize();
    final cache = _cache;
    cache['history:$complaintId'] = history.map((item) => {
      'id': item.id,
      'complaint_id': item.complaintId,
      'status': item.status,
      'note': item.note,
      'created_at': item.createdAt.toIso8601String(),
    }).toList();
    _state['cache'] = cache;
    await _persist();
  }

  List<StatusHistory> cachedHistory(String complaintId) {
    final cache = _cache;
    final rows = cache['history:$complaintId'] as List? ?? const [];
    final result = rows.map((row) => StatusHistory.fromJson(Map<String, dynamic>.from(row as Map))).toList();
    final pending = (_state['pending'] as List? ?? const []).where((row) => (row as Map)['id'] == complaintId);
    for (final row in pending) {
      final item = Map<String, dynamic>.from(row as Map);
      result.add(StatusHistory(
        id: '${item['id']}-local',
        complaintId: item['id'] as String,
        status: 'pendiente_sincronizacion',
        note: 'Guardada en este dispositivo. Se enviará automáticamente cuando haya conexión.',
        createdAt: DateTime.parse(item['created_at'] as String),
      ));
    }
    return result;
  }

  Future<void> cacheCategories(List<Category> categories) async {
    await initialize();
    final cache = _cache;
    cache['categories'] = categories.map((item) => {
      'id': item.id, 'code': item.code, 'name': item.name, 'description': item.description,
    }).toList();
    _state['cache'] = cache;
    await _persist();
  }

  List<Category> cachedCategories() {
    final rows = _cache['categories'] as List? ?? const [];
    return rows.map((row) => Category.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<void> cacheAuthorities(List<Authority> authorities) async {
    await initialize();
    final cache = _cache;
    cache['authorities'] = authorities.map((item) => {
      'id': item.id, 'nombre': item.nombre, 'sigla': item.sigla, 'tipo': item.tipo,
      'descripcion': item.descripcion, 'is_active': item.isActive,
    }).toList();
    _state['cache'] = cache;
    await _persist();
  }

  List<Authority> cachedAuthorities() {
    final rows = _cache['authorities'] as List? ?? const [];
    return rows.map((row) => Authority.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<void> cacheProfile(String userId, Profile profile) async {
    await initialize();
    final cache = _cache;
    cache['profile:$userId'] = {
      'id': profile.id, 'full_name': profile.fullName, 'dni': profile.dni,
      'phone': profile.phone, 'district': profile.district, 'role': profile.role,
      'autoridad_id': profile.autoridadId,
      'created_at': profile.createdAt?.toIso8601String(),
    };
    _state['cache'] = cache;
    await _persist();
  }

  Profile? cachedProfile(String userId) {
    final value = _cache['profile:$userId'];
    return value is Map ? Profile.fromJson(Map<String, dynamic>.from(value)) : null;
  }

  Future<void> cacheNotifications(String userId, List<AppNotification> notifications) async {
    await initialize();
    final cache = _cache;
    cache['notifications:$userId'] = notifications.map((item) => {
      'id': item.id,
      'user_id': item.userId,
      'complaint_id': item.complaintId,
      'title': item.title,
      'body': item.body,
      'is_read': item.isRead,
      'created_at': item.createdAt.toIso8601String(),
    }).toList();
    _state['cache'] = cache;
    await _persist();
  }

  List<AppNotification> cachedNotifications(String userId) {
    final rows = _cache['notifications:$userId'] as List? ?? const [];
    return rows.map((row) => AppNotification.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  /// Registra avisos locales persistentes para eventos del flujo offline.
  /// El ID determinista evita duplicados si el mismo evento se procesa más de una vez.
  Future<void> addLocalNotification({
    required String id,
    required String userId,
    required String complaintId,
    required String title,
    required String body,
    DateTime? createdAt,
  }) async {
    await initialize();
    final cache = _cache;
    final rows = List<Map<String, dynamic>>.from(
      (cache['local_notifications'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map)),
    );
    rows.removeWhere((item) => item['id'] == id);
    rows.add({
      'id': id,
      'user_id': userId,
      'complaint_id': complaintId,
      'title': title,
      'body': body,
      'is_read': false,
      'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
    });
    rows.sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));
    cache['local_notifications'] = rows;
    _state['cache'] = cache;
    await _persist();
  }

  Future<void> markLocalNotificationRead(String notificationId) async {
    await initialize();
    final cache = _cache;
    final rows = List<Map<String, dynamic>>.from(
      (cache['local_notifications'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map)),
    );
    final index = rows.indexWhere((item) => item['id'] == notificationId);
    if (index < 0) return;
    rows[index]['is_read'] = true;
    cache['local_notifications'] = rows;
    _state['cache'] = cache;
    await _persist();
  }

  List<AppNotification> localNotifications(String userId) {
    final rows = _cache['local_notifications'] as List? ?? const [];
    return rows
        .map((item) => AppNotification.fromJson(Map<String, dynamic>.from(item as Map)))
        .where((item) => item.userId == userId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> savePendingComplaint({
    required Map<String, dynamic> complaint,
    required List<ComplaintAttachment> attachments,
  }) async {
    await initialize();
    final id = complaint['id'] as String;
    final root = _stateFile!.parent;
    final mediaDirectory = Directory('${root.path}/media');
    await mediaDirectory.create(recursive: true);
    final storedMedia = <Map<String, dynamic>>[];
    for (var index = 0; index < attachments.length; index++) {
      final item = attachments[index];
      final safeName = item.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = '${mediaDirectory.path}/${id}_${index}_$safeName';
      await File(path).writeAsBytes(item.bytes, flush: true);
      storedMedia.add({
        'name': item.name, 'media_type': item.mediaType,
        'content_type': item.contentType, 'path': path, 'uploaded': false,
      });
    }
    final row = <String, dynamic>{
      ...complaint,
      'status': 'pendiente_sincronizacion',
      'sync_state': 'pending',
      'media': storedMedia,
    };
    final rows = List<Map<String, dynamic>>.from(
      (_state['pending'] as List? ?? const []).map((x) => Map<String, dynamic>.from(x as Map)),
    );
    rows.removeWhere((item) => item['id'] == id);
    rows.add(row);
    _state['pending'] = rows;
    await _persist();
  }

  Map<String, dynamic>? pendingById(String id) {
    final rows = (_state['pending'] as List? ?? const []);
    for (final value in rows) {
      final row = Map<String, dynamic>.from(value as Map);
      if (row['id'] == id) return row;
    }
    return null;
  }

  Future<List<ComplaintAttachment>> allAttachmentsFor(String complaintId) async {
    await initialize();
    final row = pendingById(complaintId);
    if (row == null) return [];
    final media = List<Map<String, dynamic>>.from(row['media'] as List? ?? const []);
    final result = <ComplaintAttachment>[];
    for (final item in media) {
      final file = File(item['path'] as String);
      if (!await file.exists()) {
        throw FileSystemException('No se encontró una evidencia local.', item['path'] as String);
      }
      result.add(ComplaintAttachment(
        name: item['name'] as String,
        mediaType: item['media_type'] as String,
        contentType: item['content_type'] as String,
        bytes: await file.readAsBytes(),
      ));
    }
    return result;
  }

  /// Reemplaza el conjunto local de evidencias al editar una denuncia.
  /// Conserva la marca de subida de los adjuntos que ya llegaron al servidor.
  Future<void> replacePendingAttachments(
    String complaintId,
    List<ComplaintAttachment> attachments,
  ) async {
    await initialize();
    final row = pendingById(complaintId);
    if (row == null) throw StateError('La denuncia pendiente ya no existe.');
    final previous = List<Map<String, dynamic>>.from(row['media'] as List? ?? const []);
    final directory = Directory('${_stateFile!.parent.path}/media');
    await directory.create(recursive: true);
    final next = <Map<String, dynamic>>[];
    for (var index = 0; index < attachments.length; index++) {
      final item = attachments[index];
      final safeName = item.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = '${directory.path}/${complaintId}_edit_${index}_$safeName';
      await File(path).writeAsBytes(item.bytes, flush: true);
      final wasUploaded = previous.any((old) =>
          old['name'] == item.name && old['uploaded'] == true);
      next.add({
        'name': item.name,
        'media_type': item.mediaType,
        'content_type': item.contentType,
        'path': path,
        'uploaded': wasUploaded,
      });
    }
    await _updatePending(complaintId, (value) {
      value['media'] = next;
      value['sync_state'] = 'pending';
      value.remove('last_error');
      value['updated_at'] = DateTime.now().toIso8601String();
    });
    final retained = next.map((item) => item['path']).toSet();
    for (final old in previous) {
      final path = old['path']?.toString();
      if (path != null && !retained.contains(path)) {
        try { await File(path).delete(); } catch (_) {}
      }
    }
  }

  Future<void> updatePendingComplaint(String id, Map<String, dynamic> changes) async {
    await _updatePending(id, (row) {
      for (final key in const [
        'category_id', 'title', 'description', 'address', 'latitude',
        'longitude', 'autoridad_id', 'entidad_publica_id',
        'entidad_publica_nombre', 'ruta_territorial_code', 'district_ubigeo',
      ]) {
        if (changes.containsKey(key)) row[key] = changes[key];
      }
      row['sync_state'] = 'pending';
      row.remove('last_error');
      row['updated_at'] = DateTime.now().toIso8601String();
    });
  }

  List<Map<String, dynamic>> pendingFor(String userId) {
    final rows = (_state['pending'] as List? ?? const [])
        .map((x) => Map<String, dynamic>.from(x as Map))
        .where((x) => x['user_id'] == userId && x['sync_state'] != 'synced')
        .toList();
    rows.sort((a, b) => (a['created_at'] as String).compareTo(b['created_at'] as String));
    return rows;
  }

  Future<List<ComplaintAttachment>> attachmentsFor(String complaintId) async {
    await initialize();
    final rows = (_state['pending'] as List? ?? const [])
        .cast<Map>()
        .where((row) => row['id'] == complaintId);
    if (rows.isEmpty) return [];
    final media = List<Map<String, dynamic>>.from(rows.first['media'] as List? ?? const []);
    final result = <ComplaintAttachment>[];
    for (final item in media.where((x) => x['uploaded'] != true)) {
      final file = File(item['path'] as String);
      if (!await file.exists()) throw FileSystemException('No se encontró una evidencia local.');
      result.add(ComplaintAttachment(
        name: item['name'] as String,
        mediaType: item['media_type'] as String,
        contentType: item['content_type'] as String,
        bytes: await file.readAsBytes(),
      ));
    }
    return result;
  }

  Future<void> markSyncing(String id) async => _updatePending(id, (row) {
    row['sync_state'] = 'syncing';
    row.remove('last_error');
  });
  Future<void> markFailed(String id, String message) async => _updatePending(id, (row) {
    row['sync_state'] = 'pending';
    row['last_error'] = message;
  });

  Future<void> markAttachmentUploaded(String id, String filename) async => _updatePending(id, (row) {
    final media = List<Map<String, dynamic>>.from(row['media'] as List? ?? const []);
    for (final item in media) {
      if (item['name'] == filename && item['uploaded'] != true) {
        item['uploaded'] = true;
        break;
      }
    }
    row['media'] = media;
  });

  Future<void> markSynced(String id, Complaint remoteComplaint) async {
    await initialize();
    final cache = _cache;
    final complaintKey = 'complaints:${remoteComplaint.userId}';
    final cached = List<Map<String, dynamic>>.from(
      (cache[complaintKey] as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map)),
    );
    cached.removeWhere((row) => row['id'] == remoteComplaint.id);
    cached.insert(0, _complaintToJson(remoteComplaint));
    cache[complaintKey] = cached;
    final historyKey = 'history:${remoteComplaint.id}';
    final historyRows = List<Map<String, dynamic>>.from(
      (cache[historyKey] as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map)),
    );
    if (!historyRows.any((row) => row['status'] != 'pendiente_sincronizacion')) {
      cache[historyKey] = [
        {
          'id': '${remoteComplaint.id}-received',
          'complaint_id': remoteComplaint.id,
          'status': remoteComplaint.status,
          'note': 'Denuncia registrada',
          'created_at': remoteComplaint.createdAt.toIso8601String(),
        },
      ];
    }
    _state['cache'] = cache;

    final rows = List<Map<String, dynamic>>.from(
      (_state['pending'] as List? ?? const []).map((x) => Map<String, dynamic>.from(x as Map)),
    );
    final removed = rows.where((row) => row['id'] == id).toList();
    rows.removeWhere((row) => row['id'] == id);
    _state['pending'] = rows;
    await _persist();

    if (removed.isNotEmpty) {
      for (final item in (removed.first['media'] as List? ?? const [])) {
        final path = (item as Map)['path']?.toString();
        if (path != null) {
          try { await File(path).delete(); } catch (_) {}
        }
      }
    }
  }

  Future<void> _updatePending(String id, void Function(Map<String, dynamic>) update) async {
    await initialize();
    final rows = List<Map<String, dynamic>>.from(
      (_state['pending'] as List? ?? const []).map((x) => Map<String, dynamic>.from(x as Map)),
    );
    final index = rows.indexWhere((row) => row['id'] == id);
    if (index < 0) return;
    update(rows[index]);
    _state['pending'] = rows;
    await _persist();
  }

  Map<String, dynamic> _complaintToJson(Complaint item) => {
    'id': item.id, 'user_id': item.userId, 'category_id': item.categoryId,
    'autoridad_id': item.autoridadId, 'entidad_publica_id': item.entidadPublicaId,
    'entidad_publica_nombre': item.entidadPublicaNombre, 'title': item.title,
    'description': item.description, 'address': item.address,
    'latitude': item.latitude, 'longitude': item.longitude, 'status': item.status,
    'priority': item.priority, 'created_at': item.createdAt.toIso8601String(),
    'updated_at': item.updatedAt.toIso8601String(),
    'denunciante_nombre': item.denuncianteNombre, 'denunciante_dni': item.denuncianteDni,
    'denunciante_email': item.denuncianteEmail, 'denunciante_telefono': item.denuncianteTelefono,
  };
}
