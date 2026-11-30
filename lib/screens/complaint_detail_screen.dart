import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/denupe_colors.dart';
import '../widgets/location_preview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../services/complaint_realtime.dart';
import '../services/offline_store.dart';
import '../services/offline_sync_service.dart';
import 'pending_complaint_edit_screen.dart';

class ComplaintDetailScreen extends StatefulWidget {
  const ComplaintDetailScreen({
    super.key,
    required this.complaintId,
    this.showStatusUpdate = false,
  });

  final String complaintId;
  final bool showStatusUpdate;

  @override
  State<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends State<ComplaintDetailScreen> {
  Complaint? _complaint;
  List<StatusHistory> _history = [];
  List<ComplaintMedia> _media = [];
  List<Authority> _autoridades = [];
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _pendingRow;
  bool _retryingSync = false;

  @override
  void initState() {
    super.initState();
    realtime.subscribeComplaint(widget.complaintId, _onStatusChanged);
    _load();
  }

  @override
  void dispose() {
    realtime.unsubscribeComplaint(widget.complaintId);
    super.dispose();
  }

  void _onStatusChanged(StatusChangedEvent event) {
    if (event.complaintId != widget.complaintId) return;
    bumpNotificationsTick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('La denuncia cambió a "${statusLabel(event.status)}"'),
      ),
    );
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final complaint = await api.complaintById(widget.complaintId);
      if (complaint == null) throw StateError('Denuncia no encontrada');
      final pending = OfflineStore.instance.pendingById(widget.complaintId);
      final online = await api.isOnline();
      final results = await Future.wait([
        api.complaintHistory(widget.complaintId),
        online
            ? api.complaintMedia(widget.complaintId).catchError((_) => <ComplaintMedia>[])
            : Future.value(<ComplaintMedia>[]),
        authorities(),
      ]);
      if (!mounted) return;
      setState(() {
        _complaint = complaint;
        _pendingRow = pending;
        _history = results[0] as List<StatusHistory>;
        _media = results[1] as List<ComplaintMedia>;
        _autoridades = results[2] as List<Authority>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DenuPeColors.background,
      appBar: AppBar(
        title: const Text('Detalle de denuncia'),
        backgroundColor: DenuPeColors.surface,
        foregroundColor: DenuPeColors.text,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: DenuPeColors.primary),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: DenuPeColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_off_outlined,
                    size: 34, color: DenuPeColors.primary),
              ),
              const SizedBox(height: 16),
              const Text(
                'No se pudo cargar la denuncia',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: DenuPeColors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Comprueba tu conexión e inténtalo nuevamente.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: DenuPeColors.text.withValues(alpha: 0.68),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.tonal(
                onPressed: _load,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final complaint = _complaint;
    if (complaint == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: Text('Denuncia no encontrada', textAlign: TextAlign.center),
        ),
      );
    }

    final shortId = complaint.id.length > 8
        ? complaint.id.substring(0, 8)
        : complaint.id;
    final authority = complaint.entidadPublicaNombre ??
        _authorityLabel(complaint.autoridadId);

    return RefreshIndicator(
      onRefresh: _load,
      color: DenuPeColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _ComplaintCodeCard(code: shortId),
          if (_pendingRow != null) ...[
            const SizedBox(height: 12),
            _buildPendingRecoveryCard(),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: DenuPeColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: DenuPeColors.border),
              boxShadow: [
                BoxShadow(
                  color: DenuPeColors.primary.withValues(alpha: 0.045),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: DenuPeColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'EXPEDIENTE CIUDADANO',
                        style: TextStyle(
                          color: DenuPeColors.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.65,
                        ),
                      ),
                    ),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  complaint.title,
                  style: const TextStyle(
                    color: DenuPeColors.text,
                    fontSize: 21,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                _StatusBanner(status: complaint.status),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined,
                        size: 14, color: DenuPeColors.accent),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Registrada el ' + _fmt(complaint.createdAt),
                        style: TextStyle(
                          color: DenuPeColors.text.withValues(alpha: 0.68),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.showStatusUpdate &&
              !{'cerrada', 'rechazada', 'archivada'}.contains(complaint.status)) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _openStatusDialog,
              icon: const Icon(Icons.edit_road_outlined),
              label: const Text('Actualizar estado de la denuncia'),
              style: FilledButton.styleFrom(
                foregroundColor: DenuPeColors.primary,
                backgroundColor: DenuPeColors.primary.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _openCommentDialog,
              icon: const Icon(Icons.comment_outlined),
              label: const Text('Agregar comentario'),
              style: OutlinedButton.styleFrom(
                foregroundColor: DenuPeColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Descripción del incidente',
            icon: Icons.subject_outlined,
            child: Text(
              complaint.description,
              style: const TextStyle(
                color: DenuPeColors.text,
                fontSize: 14,
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Información del reporte',
            icon: Icons.assignment_outlined,
            child: Column(
              children: [
                _InfoRow(
                  label: 'Categoría',
                  detail: _categoryLabel(complaint.categoryId),
                  icon: Icons.category_outlined,
                ),
                if (_notBlank(authority))
                  _InfoRow(
                    label: 'Entidad asignada',
                    detail: authority,
                    icon: Icons.account_balance_outlined,
                  ),
                _InfoRow(
                  label: 'Fecha de registro',
                  detail: _fmt(complaint.createdAt),
                  icon: Icons.event_outlined,
                ),
                _InfoRow(
                  label: 'Última actualización',
                  detail: _fmt(complaint.updatedAt),
                  icon: Icons.update_outlined,
                ),
              ],
            ),
          ),
          if ((complaint.address != null &&
                  complaint.address!.trim().isNotEmpty) ||
              (complaint.latitude != null && complaint.longitude != null)) ...[
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Ubicación del incidente',
              icon: Icons.location_on_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_notBlank(complaint.address))
                    _InfoRow(
                      label: 'Dirección o referencia',
                      detail: complaint.address!.trim(),
                      icon: Icons.place_outlined,
                    ),
                  if (complaint.latitude != null &&
                      complaint.longitude != null)
                    _InfoRow(
                      label: 'Coordenadas',
                      detail: complaint.latitude!.toStringAsFixed(6) +
                          ', ' +
                          complaint.longitude!.toStringAsFixed(6),
                      icon: Icons.my_location_outlined,
                    ),
                  if (complaint.latitude != null &&
                      complaint.longitude != null) ...[
                    const SizedBox(height: 12),
                    LocationPreview(
                      height: 190,
                      latitude: complaint.latitude,
                      longitude: complaint.longitude,
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_media.isNotEmpty) ...[
            const SizedBox(height: 12),
            ..._buildMediaSection(),
          ],
          if (widget.showStatusUpdate && complaint.hasDenuncianteData) ...[
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Datos del denunciante',
              icon: Icons.person_outline,
              child: Column(
                children: [
                  if (_notBlank(complaint.denuncianteNombre))
                    _InfoRow(
                      label: 'Nombre',
                      detail: complaint.denuncianteNombre!.trim(),
                      icon: Icons.badge_outlined,
                    ),
                  if (_notBlank(complaint.denuncianteDni))
                    _InfoRow(
                      label: 'DNI',
                      detail: complaint.denuncianteDni!.trim(),
                      icon: Icons.fingerprint,
                    ),
                  if (_notBlank(complaint.denuncianteEmail))
                    _InfoRow(
                      label: 'Correo',
                      detail: complaint.denuncianteEmail!.trim(),
                      icon: Icons.email_outlined,
                    ),
                  if (_notBlank(complaint.denuncianteTelefono))
                    _InfoRow(
                      label: 'Teléfono',
                      detail: complaint.denuncianteTelefono!.trim(),
                      icon: Icons.phone_outlined,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Historial de seguimiento',
            icon: Icons.timeline_outlined,
            subtitle: 'Consulta cómo ha evolucionado la atención de tu reporte',
            child: _history.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Icon(Icons.hourglass_empty,
                            color: DenuPeColors.primary.withValues(alpha: 0.75)),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Esta denuncia aún no tiene actualizaciones.',
                            style: TextStyle(
                              color: DenuPeColors.text,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: List.generate(
                      _history.length,
                      (index) => _HistoryTile(
                        entry: _history[index],
                        isLast: index == _history.length - 1,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }


  Widget _buildPendingRecoveryCard() {
    final error = _pendingRow?['last_error']?.toString();
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: DenuPeColors.warning.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DenuPeColors.warning.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.cloud_upload_outlined, color: DenuPeColors.warningText),
            SizedBox(width: 8),
            Expanded(child: Text('Denuncia guardada en este dispositivo',
              style: TextStyle(fontWeight: FontWeight.w800, color: DenuPeColors.warningText))),
          ]),
          const SizedBox(height: 6),
          Text(
            error == null || error.isEmpty
                ? 'Todavía no se ha confirmado su recepción en el servidor.'
                : 'Último intento: $error',
            style: const TextStyle(fontSize: 12, height: 1.4, color: DenuPeColors.text),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _retryingSync ? null : _retryPendingSync,
              icon: _retryingSync
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.sync),
              label: Text(_retryingSync ? 'Enviando denuncia...' : 'Reintentar envío'),
              style: FilledButton.styleFrom(backgroundColor: DenuPeColors.primary),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _retryingSync ? null : _editPendingComplaint,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar denuncia'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _retryPendingSync() async {
    if (_retryingSync) return;
    setState(() => _retryingSync = true);
    OfflineSyncResult? result;
    String? failure;
    try {
      result = await OfflineSyncService.instance.synchronizeOnEntry(
        complaintId: widget.complaintId,
      );
    } catch (error) {
      failure = error.toString();
    } finally {
      if (mounted) setState(() => _retryingSync = false);
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    final message = failure != null
        ? 'No se pudo completar el reenvío: $failure'
        : result!.sent > 0
            ? 'La denuncia fue enviada correctamente.'
            : result.offline
                ? 'No se puede contactar con el servidor. Comprueba tu conexión.'
                : result.failed > 0
                    ? (_pendingRow?['last_error']?.toString() ??
                        'El servidor rechazó el envío. Revisa los datos e inténtalo nuevamente.')
                    : _pendingRow == null
                        ? 'La denuncia ya no está pendiente de sincronización.'
                        : 'No se encontró una denuncia pendiente para reenviar.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    if (result != null && result.sent > 0) bumpNotificationsTick();
  }

  Future<void> _editPendingComplaint() async {
    final row = _pendingRow;
    if (row == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PendingComplaintEditScreen(pending: row)),
    );
    if (saved == true && mounted) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cambios guardados localmente. Ahora puedes reintentar el envío.')),
      );
    }
  }

  String _categoryLabel(String? id) => categoryNameFromCache(id);

  String _authorityLabel(String? id) => authorityNameOf(_autoridades, id);

  List<Widget> _buildMediaSection() {
    return [
      _SectionCard(
        title: 'Evidencias adjuntas',
        icon: Icons.photo_library_outlined,
        subtitle: 'Fotografías y videos relacionados con el incidente',
        child: SizedBox(
          height: 126,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _media.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = _media[index];
              return _MediaTile(
                media: item,
                onDelete: () => _confirmDeleteMedia(item),
              );
            },
          ),
        ),
      ),
    ];
  }

  Future<void> _confirmDeleteMedia(ComplaintMedia media) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar adjunto'),
        content: const Text('¿Seguro que quieres eliminar este adjunto?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await api.deleteComplaintMedia(media);
      _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar el adjunto')),
      );
    }
  }

  Future<void> _openCommentDialog() async {
    final comment = await showDialog<String>(
      context: context,
      builder: (_) => const _CommentDialog(),
    );
    if (comment == null || comment.trim().isEmpty || !mounted) return;
    try {
      await api.addComplaintComment(
        complaintId: widget.complaintId,
        comment: comment,
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comentario registrado correctamente')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo registrar el comentario')),
      );
    }
  }

  Future<void> _openStatusDialog() async {
    final complaint = _complaint;
    if (complaint == null) return;
    final result = await showDialog<({String status, String note})>(
      context: context,
      builder: (_) => _StatusDialog(currentStatus: complaint.status),
    );
    if (result == null || !mounted) return;
    try {
      await api.updateComplaintStatus(
        complaintId: widget.complaintId,
        newStatus: result.status,
        note: result.note.isEmpty ? null : result.note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Estado actualizado')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar el estado: ${e.toString()}')),
      );
    }
  }
}

class _ComplaintCodeCard extends StatelessWidget {
  const _ComplaintCodeCard({required this.code});

  final String code;

  Future<void> _copyCode(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: '#${code.toUpperCase()}'));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Código copiado al portapapeles')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
      decoration: BoxDecoration(
        color: DenuPeColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: DenuPeColors.warning.withValues(alpha: 0.32),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.confirmation_number_outlined,
                      color: DenuPeColors.warningText,
                      size: 17,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'CÓDIGO DE DENUNCIA',
                      style: TextStyle(
                        color: DenuPeColors.warningText.withValues(alpha: 0.88),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.75,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  '#${code.toUpperCase()}',
                  style: const TextStyle(
                    color: DenuPeColors.warningText,
                    fontSize: 23,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Identificador único de tu denuncia',
                  style: TextStyle(
                    color: DenuPeColors.warningText.withValues(alpha: 0.82),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Copiar código',
            onPressed: () => _copyCode(context),
            style: IconButton.styleFrom(
              foregroundColor: DenuPeColors.warningText,
              backgroundColor: DenuPeColors.warning.withValues(alpha: 0.16),
              minimumSize: const Size(42, 42),
            ),
            icon: const Icon(Icons.copy_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

class _CommentDialog extends StatefulWidget {
  const _CommentDialog();

  @override
  State<_CommentDialog> createState() => _CommentDialogState();
}

class _CommentDialogState extends State<_CommentDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _controller.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Agregar comentario'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        maxLength: 2000,
        decoration: const InputDecoration(
          hintText: 'Escribe una observación sobre la atención de la denuncia',
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
          child: const Text('Guardar comentario'),
        ),
      ],
    );
  }
}

class _StatusDialog extends StatefulWidget {
  const _StatusDialog({required this.currentStatus});

  final String currentStatus;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  String? _status;
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const transitions = <String, Set<String>>{
      'recibida': {'en_revision', 'en_proceso', 'resuelta', 'rechazada', 'archivada'},
      'en_revision': {'en_proceso', 'resuelta', 'rechazada', 'archivada'},
      'en_proceso': {'resuelta', 'rechazada', 'archivada'},
      'resuelta': {'cerrada'},
    };
    final allowed = transitions[widget.currentStatus] ?? const <String>{};
    final options = statusLabels.entries
        .where((entry) => allowed.contains(entry.key))
        .toList();
    return AlertDialog(
      title: const Text('Actualizar estado'),
      content: SizedBox(
        width: 420,
        height: 196,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Nuevo estado'),
              items: options
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (value) => setState(() => _status = value),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextFormField(
                controller: _noteController,
                expands: true,
                minLines: null,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  hintText: 'Comentario para el ciudadano',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _status == null
              ? null
              : () => Navigator.pop(
                    context,
                    (
                      status: _status!,
                      note: _noteController.text.trim(),
                    ),
                  ),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';

bool _notBlank(String? v) => v != null && v.trim().isNotEmpty;

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    final isInProgress = status == 'en_proceso';
    final foreground = isInProgress ? DenuPeColors.warningText : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: [
          Icon(_statusIcon(status), color: foreground, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ESTADO ACTUAL',
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.72),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusLabel(status),
                  style: TextStyle(
                    color: foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Icon(status == 'pendiente_sincronizacion' ? Icons.schedule : Icons.verified_outlined,
              color: foreground.withValues(alpha: 0.75), size: 19),
        ],
      ),
    );
  }
}

class _MediaTile extends StatefulWidget {
  const _MediaTile({required this.media, this.onDelete});

  final ComplaintMedia media;
  final VoidCallback? onDelete;

  @override
  State<_MediaTile> createState() => _MediaTileState();
}

class _MediaTileState extends State<_MediaTile> {
  String? _url;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final existingUrl = widget.media.url.trim();
    if (existingUrl.isNotEmpty) {
      _url = existingUrl;
    } else {
      _loadSignedUrl();
    }
  }

  Future<void> _loadSignedUrl() async {
    setState(() => _url = null);
    try {
      final url = await api.complaintMediaSignedUrl(widget.media.storageKey);
      if (!mounted) return;
      setState(() => _url = url);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _openVideo() async {
    final url = _url;
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _openImage() {
    final url = _url;
    if (url == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
            errorBuilder: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white54,
              size: 48,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget preview;
    if (_failed) {
      preview = Container(
        width: 120,
        height: 96,
        color: Colors.grey.shade200,
        child: const Icon(Icons.broken_image_outlined),
      );
    } else if (widget.media.isImage) {
      final url = _url;
      preview = GestureDetector(
        onTap: url == null ? null : _openImage,
        child: Container(
          width: 120,
          height: 96,
          color: Colors.grey.shade200,
          child: url == null
              ? const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Image.network(
                  url,
                  width: 120,
                  height: 96,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                  ),
                ),
        ),
      );
    } else {
      preview = GestureDetector(
        onTap: _url == null ? null : _openVideo,
        child: Container(
          width: 120,
          height: 96,
          color: Colors.black87,
          child: Center(
            child: _url == null
                ? const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  )
                : const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_circle_fill,
                          color: Colors.white, size: 36),
                      SizedBox(height: 2),
                      Icon(Icons.videocam, color: Colors.white54, size: 14),
                    ],
                  ),
          ),
        ),
      );
    }
    return SizedBox(
      width: 120,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              children: [
                preview,
                if (widget.onDelete != null)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: InkWell(
                      onTap: () => _delete(),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child:
                            const Icon(Icons.close, color: Colors.white, size: 16),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.media.isImage ? 'Imagen' : 'Video',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _delete() async {
    final callback = widget.onDelete;
    if (callback != null) callback();
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DenuPeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DenuPeColors.border),
        boxShadow: [
          BoxShadow(
            color: DenuPeColors.primary.withValues(alpha: 0.035),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: DenuPeColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: DenuPeColors.primary, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: DenuPeColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 7),
            Text(
              subtitle!,
              style: TextStyle(
                color: DenuPeColors.text.withValues(alpha: 0.62),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.detail,
    this.icon = Icons.info_outline,
  });

  final String label;
  final String detail;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: DenuPeColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: DenuPeColors.text.withValues(alpha: 0.58),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    color: DenuPeColors.text,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, required this.isLast});

  final StatusHistory entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(entry.status);
    final note = entry.note ?? '';
    final isComment = note.startsWith('[COMENTARIO] ');
    final visibleNote = isComment ? note.substring('[COMENTARIO] '.length) : note;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 1.5),
                  ),
                  child: Icon(_statusIcon(entry.status), size: 16, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: DenuPeColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: isLast ? 0 : 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DenuPeColors.surface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: DenuPeColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isComment ? 'Comentario del trabajador' : statusLabel(entry.status),
                    style: TextStyle(
                      color: color,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (visibleNote.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      visibleNote,
                      style: const TextStyle(
                        color: DenuPeColors.text,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 13, color: Color(0xFF64748B)),
                      const SizedBox(width: 5),
                      Text(
                        _fmt(entry.createdAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF64748B),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color _statusColor(String status) {
  switch (status) {
    case 'pendiente_sincronizacion':
      return DenuPeColors.warning;
    case 'en_revision':
      return DenuPeColors.primary;
    case 'en_proceso':
      return DenuPeColors.warning;
    case 'resuelta':
      return DenuPeColors.success;
    case 'cerrada':
      return DenuPeColors.primaryDark;
    case 'rechazada':
      return DenuPeColors.error;
    case 'archivada':
      return Colors.grey;
    default:
      return Colors.blueGrey;
  }
}

IconData _statusIcon(String status) {
  switch (status) {
    case 'pendiente_sincronizacion':
      return Icons.cloud_upload_outlined;
    case 'en_revision':
      return Icons.manage_search;
    case 'en_proceso':
      return Icons.build_circle_outlined;
    case 'resuelta':
      return Icons.check_circle_outline;
    case 'cerrada':
      return Icons.lock_outline;
    case 'rechazada':
      return Icons.cancel_outlined;
    case 'archivada':
      return Icons.archive_outlined;
    default:
      return Icons.assignment_late_outlined;
  }
}