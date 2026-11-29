import 'package:flutter/material.dart';

import '../theme/denupe_colors.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../services/complaint_realtime.dart';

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
      final results = await Future.wait([
        api.complaintById(widget.complaintId),
        api.complaintHistory(widget.complaintId),
        api.complaintMedia(widget.complaintId),
        authorities(),
      ]);
      if (!mounted) return;
      setState(() {
        _complaint = results[0] as Complaint?;
        _history = results[1] as List<StatusHistory>;
        _media = results[2] as List<ComplaintMedia>;
        _autoridades = results[3] as List<Authority>;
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
      appBar: AppBar(title: const Text('Denuncia')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            const Text('No se pudo cargar la denuncia', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: _load, child: const Text('Reintentar')),
          ],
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatusBanner(status: complaint.status),
          if (widget.showStatusUpdate) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _openStatusDialog,
              icon: const Icon(Icons.update),
              label: const Text('Cambiar estado'),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            complaint.title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(complaint.description, style: const TextStyle(fontSize: 15)),
          if (_media.isNotEmpty) ..._buildMediaSection(),
          const Divider(height: 32),
          _InfoRow(label: 'Categoría', detail: _categoryLabel(complaint.categoryId)),
          _InfoRow(label: 'Entidad asignada', detail: complaint.entidadPublicaNombre ?? _authorityLabel(complaint.autoridadId)),
          if (complaint.address != null && complaint.address!.isNotEmpty)
            _InfoRow(label: 'Ubicación', detail: complaint.address!),
          if (complaint.latitude != null && complaint.longitude != null)
            _InfoRow(
              label: 'Coordenadas',
              detail:
                  '${complaint.latitude!.toStringAsFixed(6)}, ${complaint.longitude!.toStringAsFixed(6)}',
            ),
          _InfoRow(
            label: 'Fecha',
            detail:
                '${_fmt(complaint.createdAt)} (actualizada: ${_fmt(complaint.updatedAt)})',
          ),
          if (widget.showStatusUpdate && complaint.hasDenuncianteData) ...[
            const Divider(height: 32),
            Text(
              'Datos del denunciante',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_notBlank(complaint.denuncianteNombre))
              _InfoRow(label: 'Nombre', detail: complaint.denuncianteNombre!.trim()),
            if (_notBlank(complaint.denuncianteDni))
              _InfoRow(label: 'DNI', detail: complaint.denuncianteDni!.trim()),
            if (_notBlank(complaint.denuncianteEmail))
              _InfoRow(
                label: 'Correo',
                detail: complaint.denuncianteEmail!.trim(),
              ),
            if (_notBlank(complaint.denuncianteTelefono))
              _InfoRow(
                label: 'Teléfono',
                detail: complaint.denuncianteTelefono!.trim(),
              ),
          ],
          const Divider(height: 32),
          Text('Seguimiento', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_history.isEmpty)
            const Text('Esta denuncia aún no tiene actualizaciones.')
          else
            ...List.generate(
              _history.length,
              (index) => _HistoryTile(
                entry: _history[index],
                isLast: index == _history.length - 1,
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  String _categoryLabel(String? id) => categoryNameFromCache(id);

  String _authorityLabel(String? id) => authorityNameOf(_autoridades, id);

  List<Widget> _buildMediaSection() {
    return [
      const SizedBox(height: 16),
      Text('Evidencias', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      SizedBox(
        height: 110,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _media.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = _media[index];
            return _MediaTile(
              media: item,
              onDelete: () => _confirmDeleteMedia(item),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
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
    final options = statusLabels.entries
        .where((e) => e.key != widget.currentStatus)
        .toList();
    return AlertDialog(
      title: const Text('Actualizar estado'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Nuevo estado'),
              items: options
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value),
                      ))
                  .toList(),
              onChanged: (value) => setState(() => _status = value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Nota (opcional)',
                hintText: 'Comentario para el ciudadano',
              ),
              maxLines: 3,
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
    final textColor = status == 'en_proceso' ? DenuPeColors.text : color;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(_statusIcon(status), color: color),
          const SizedBox(width: 8),
          Text(
            'Estado: ${statusLabel(status)}',
            style: TextStyle(
              color: textColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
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
    _loadSignedUrl();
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.detail});

  final String label;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style,
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: detail),
          ],
        ),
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
                    color: color.withValues(alpha: 0.12),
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
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: DenuPeColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusLabel(entry.status),
                    style: TextStyle(
                      color: color,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (entry.note != null && entry.note!.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      entry.note!,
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
    case 'en_revision':
      return DenuPeColors.primary;
    case 'en_proceso':
      return DenuPeColors.warning;
    case 'resuelta':
      return DenuPeColors.success;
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
    case 'en_revision':
      return Icons.manage_search;
    case 'en_proceso':
      return Icons.build_circle_outlined;
    case 'resuelta':
      return Icons.check_circle_outline;
    case 'rechazada':
      return Icons.cancel_outlined;
    case 'archivada':
      return Icons.archive_outlined;
    default:
      return Icons.assignment_late_outlined;
  }
}