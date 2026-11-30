import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/denupe_colors.dart';
import 'new_complaint_screen.dart';

/// La edición de una denuncia pendiente utiliza el mismo flujo de creación:
/// datos, IA, ubicación, evidencias y selección/recomendación de entidad.
class PendingComplaintEditScreen extends StatelessWidget {
  const PendingComplaintEditScreen({super.key, required this.pending});
  final Map<String, dynamic> pending;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DenuPeColors.background,
      appBar: AppBar(
        title: const Text('Editar denuncia pendiente'),
        backgroundColor: DenuPeColors.surface,
        foregroundColor: DenuPeColors.text,
        elevation: 0,
      ),
      body: NuevaDenunciaScreen(pendingComplaint: pending),
    );
  }
}
