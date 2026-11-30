import 'dart:async';

import 'app_scope.dart';
import 'offline_store.dart';

class OfflineSyncResult {
  const OfflineSyncResult({this.sent = 0, this.failed = 0, this.offline = false});
  final int sent;
  final int failed;
  final bool offline;
}

/// Envía los registros locales conservando el UUID para que el backend
/// responda idempotentemente si una solicitud anterior sí llegó a crearse.
class OfflineSyncService {
  OfflineSyncService._();
  static final OfflineSyncService instance = OfflineSyncService._();
  Future<void> _queue = Future<void>.value();

  Future<OfflineSyncResult> synchronizeOnEntry({String? complaintId}) {
    // Serializa los reintentos manuales y la sincronización automática. Antes
    // se devolvía un resultado vacío si otra sincronización estaba activa,
    // haciendo que el botón pareciera no funcionar.
    final completer = Completer<OfflineSyncResult>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await _synchronize(complaintId: complaintId));
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<OfflineSyncResult> _synchronize({String? complaintId}) async {
    if (!api.isAuthenticated || api.currentUser == null) {
      return const OfflineSyncResult(failed: 1);
    }
    if (!await api.isOnline(force: true)) {
        return const OfflineSyncResult(offline: true);
      }
      final userId = api.currentUser!.id;
      final store = OfflineStore.instance;
      final rows = store.pendingFor(userId).where(
        (row) => complaintId == null || row['id'] == complaintId,
      ).toList();
      var sent = 0;
      var failed = 0;
      for (final row in rows) {
        final id = row['id'] as String;
        try {
          await store.markSyncing(id);
          final districtUbigeo = (row['district_ubigeo'] as String?)?.trim();
          // El backend solo acepta una ruta territorial si viene acompañada
          // por un UBIGEO válido. Si no está disponible, se registra sin ruta
          // y queda pendiente de asignación institucional en el servidor.
          final routeCode = districtUbigeo == null || districtUbigeo.isEmpty
              ? null
              : row['ruta_territorial_code'] as String?;
          final complaint = await api.createComplaint(
            clientRequestId: id,
            categoryId: (row['category_id'] ?? '').toString(),
            title: (row['title'] ?? '').toString(),
            description: (row['description'] ?? '').toString(),
            address: row['address'] as String?,
            latitude: (row['latitude'] as num?)?.toDouble(),
            longitude: (row['longitude'] as num?)?.toDouble(),
            autoridadId: row['autoridad_id'] as String?,
            entidadPublicaId: row['entidad_publica_id'] as String?,
            entidadPublicaNombre: row['entidad_publica_nombre'] as String?,
            rutaTerritorialCode: routeCode,
            districtUbigeo: districtUbigeo?.isEmpty == true ? null : districtUbigeo,
          );
          // Las evidencias ya subidas se marcan individualmente. Un reintento
          // posterior nunca vuelve a subirlas.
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
          await store.addLocalNotification(
            id: 'offline-sent-$id',
            userId: userId,
            complaintId: complaint.id,
            title: 'Denuncia enviada correctamente',
            body: '“${row['title'] ?? 'Tu denuncia'}” salió de la cola sin conexión y fue registrada. Desde ahora recibirás aquí las actualizaciones de su estado.',
          );
          bumpNotificationsTick();
          sent++;
        } catch (error) {
          await store.markFailed(id, _friendlyError(error));
          failed++;
        }
      }
    return OfflineSyncResult(sent: sent, failed: failed);
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    final lower = message.toLowerCase();
    if (lower.contains('ruta_territorial_invalida') ||
        lower.contains('ruta territorial invalida')) {
      return 'La asignación territorial no coincide con el distrito. Edita la denuncia o envíala sin una entidad seleccionada.';
    }
    if (lower.contains('401') || lower.contains('no_authenticated') ||
        lower.contains('sesión')) {
      return 'Tu sesión necesita actualizarse. Inicia sesión nuevamente y vuelve a sincronizar.';
    }
    if (lower.contains('ubigeo')) {
      return 'Falta validar el distrito de la ubicación. Edita la denuncia y vuelve a intentarlo.';
    }
    if (lower.contains('socket') || lower.contains('timed out') ||
        lower.contains('network') || lower.contains('conexión')) {
      return 'No se pudo conectar con el servidor. Se reintentará cuando la conexión esté disponible.';
    }
    return message.isEmpty
        ? 'No se pudo enviar la denuncia. Revisa los datos e inténtalo nuevamente.'
        : message;
  }
}
