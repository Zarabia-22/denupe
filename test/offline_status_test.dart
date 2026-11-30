import 'package:flutter_test/flutter_test.dart';
import 'package:denupe/models.dart';

void main() {
  test('pending offline complaint has a readable synchronization status', () {
    expect(statusLabel('pendiente_sincronizacion'), 'Pendiente de sincronización');
  });

  test('status history preserves a locally pending report state', () {
    final entry = StatusHistory(
      id: 'local-entry',
      complaintId: 'local-complaint',
      status: 'pendiente_sincronizacion',
      note: 'Guardada en este dispositivo',
      createdAt: DateTime(2026, 11, 29),
    );

    expect(statusLabel(entry.status), 'Pendiente de sincronización');
    expect(entry.note, 'Guardada en este dispositivo');
  });
}
