import 'app_scope.dart';
import 'offline_store.dart';

class OfflineSyncResult {
  const OfflineSyncResult({this.sent = 0, this.failed = 0, this.offline = false});
  final int sent;
  final int failed;
  final bool offline;
}

/// Reintenta siempre con el mismo UUID de cliente; el backend lo trata como
/// clave idempotente y devuelve la denuncia original si ya fue creada.
class OfflineSyncService {
  OfflineSyncService._();
  static final OfflineSyncService instance = OfflineSyncService._();
  bool _running = false;

  Future<OfflineSyncResult> synchronizeOnEntry() async {
    if (_running || !api.isAuthenticated || api.currentUser == null) {
      return const OfflineSyncResult();
    }
    _running = true;
    try {
      if (!await api.isOnline()) return const OfflineSyncResult(offline: true);
      final userId = api.currentUser!.id;
      final store = OfflineStore.instance;
      var sent = 0;
      var failed = 0;
      for (final row in store.pendingFor(userId)) {
        final id = row['id'] as String;
        try {
          await store.markSyncing(id);
          final complaint = await api.createComplaint(
            clientRequestId: id,
            categoryId: (row['category_id'] ?? '').toString(),
            title: row['title'] as String,
            description: row['description'] as String,
            address: row['address'] as String?,
            latitude: (row['latitude'] as num?)?.toDouble(),
            longitude: (row['longitude'] as num?)?.toDouble(),
            autoridadId: row['autoridad_id'] as String?,
            entidadPublicaId: row['entidad_publica_id'] as String?,
            entidadPublicaNombre: row['entidad_publica_nombre'] as String?,
            rutaTerritorialCode: row['ruta_territorial_code'] as String?,
            districtUbigeo: row['district_ubigeo'] as String?,
          );
          final attachments = await store.attachmentsFor(id);
          for (final item in attachments) {
            await api.uploadComplaintMedia(
              complaintId: complaint.id,
              bytes: item.bytes,
              filename: item.name,
              contentType: item.contentType,
              mediaType: item.mediaType,
            );
            await store.markAttachmentUploaded(id, item.name);
          }
          await api.complaintHistory(complaint.id);
          await store.markSynced(id, complaint);
          sent++;
        } catch (error) {
          await store.markFailed(id, error.toString());
          failed++;
        }
      }
      return OfflineSyncResult(sent: sent, failed: failed);
    } finally {
      _running = false;
    }
  }
}
