import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/denupe_colors.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../services/offline_store.dart';
import 'complaint_detail_screen.dart';

class NotificacionesScreen extends StatefulWidget {
  const NotificacionesScreen({
    super.key,
    this.tick = 0,
    this.isStaff = false,
  });

  /// Contador global que se incrementa cuando cambian las notificaciones.
  final int tick;
  final bool isStaff;

  @override
  State<NotificacionesScreen> createState() => _NotificacionesScreenState();
}

class _NotificacionesScreenState extends State<NotificacionesScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;
  String? _error;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // El trabajador recibe nuevas denuncias en su bandeja de notificaciones
    // aunque permanezca en otra pestaña del IndexedStack.
    if (widget.isStaff) {
      _refreshTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _load(showSpinner: false);
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(NotificacionesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) {
      _load(showSpinner: false);
    }
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner && mounted) setState(() => _loading = true);
    final userId = api.currentUser?.id;
    final localItems = userId == null
        ? <AppNotification>[]
        : OfflineStore.instance.localNotifications(userId);
    try {
      final remoteItems = await api.notifications();
      if (!mounted) return;
      final merged = <String, AppNotification>{
        for (final item in remoteItems) item.id: item,
        for (final item in localItems) item.id: item,
      };
      final items = merged.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      setState(() {
        _items = items;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = localItems;
        _loading = false;
        // Si hay avisos locales, se muestran aunque el servidor no responda.
        _error = localItems.isEmpty ? e.toString() : null;
      });
    }
  }

  Future<void> _open(AppNotification notification) async {
    final complaintId = notification.complaintId;
    if (complaintId != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ComplaintDetailScreen(complaintId: complaintId),
        ),
      );
    }
    if (!notification.isRead) {
      if (notification.id.startsWith('offline-')) {
        await OfflineStore.instance.markLocalNotificationRead(notification.id);
        bumpNotificationsTick();
      } else if (await api.isOnline(force: true)) {
        try {
          await api.markNotificationRead(notification.id);
          bumpNotificationsTick();
        } catch (_) {}
      }
    }
  }

  Future<void> _markAllRead() async {
    if (!await api.isOnline(force: true)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Necesitas conexión para actualizar las notificaciones.')),
      );
      return;
    }
    try {
      await api.markAllNotificationsRead();
      bumpNotificationsTick();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            const Text('No se pudieron cargar las notificaciones', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: _load, child: const Text('Reintentar')),
          ],
          ),
        ),
      );
    }
    final hasUnread = _items.any((n) => !n.isRead);
    return Column(
      children: [
        if (_items.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: TextButton.icon(
                onPressed: hasUnread ? _markAllRead : null,
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Marcar todas como leídas'),
              ),
            ),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_none, size: 56),
                      SizedBox(height: 12),
                      Text(
                        'No hay alertas. Te avisaremos aquí cuando tu denuncia cambie de estado.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final group in ['Hoy', 'Esta semana', 'Más antiguas']) ...[
                        if (_items.any((n) => _notificationGroup(n.createdAt) == group)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
                            child: Text(group, style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: DenuPeColors.text,
                            )),
                          ),
                          for (final item in _items.where(
                              (n) => _notificationGroup(n.createdAt) == group)) ...[
                            _NotificationCard(
                              notification: item,
                              onTap: () => _open(item),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = '${notification.title} ${notification.body ?? ''}'.toLowerCase();
    final rejected = text.contains('rechaz') || text.contains('error');
    final resolved = text.contains('resuelt') || text.contains('atendid');
    final isNewComplaint = text.contains('nueva denuncia');
    final progress = text.contains('proceso') || text.contains('revisi');
    final color = rejected ? DenuPeColors.error
        : resolved ? DenuPeColors.success
        : isNewComplaint ? DenuPeColors.accent
        : progress ? DenuPeColors.warning : DenuPeColors.primary;
    final background = rejected ? const Color(0xFFFCE8E6)
        : resolved ? const Color(0xFFE7F4E9)
        : isNewComplaint ? const Color(0xFFE0F2F1)
        : progress ? const Color(0xFFFFF4D6) : const Color(0xFFE3F2FD);
    final icon = rejected ? Icons.cancel_outlined
        : resolved ? Icons.check_circle_outline
        : isNewComplaint ? Icons.assignment_add
        : progress ? Icons.pending_outlined : Icons.notifications_active_outlined;
    return Card(
      color: background,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: color,
                child: Icon(icon,
                  color: progress && !rejected && !resolved
                      ? DenuPeColors.text
                      : Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notification.title, style: const TextStyle(fontWeight: FontWeight.bold, color: DenuPeColors.text)),
                  if (notification.body != null && notification.body!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(notification.body!, style: const TextStyle(color: DenuPeColors.text)),
                  ],
                  const SizedBox(height: 6),
                  Text(_fmt(notification.createdAt), style: TextStyle(fontSize: 12, color: color)),
                ],
              )),
              const Icon(Icons.chevron_right, color: DenuPeColors.text),
            ],
          ),
        ),
      ),
    );
  }
}

String _fmt(DateTime d) =>
    '${d.day}/${d.month}/${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
String _notificationGroup(DateTime created) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(created.year, created.month, created.day);
  if (day == today) return 'Hoy';
  if (today.difference(day).inDays < 7) return 'Esta semana';
  return 'Más antiguas';
}
