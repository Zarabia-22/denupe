import 'dart:async';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/app_scope.dart';
import '../services/offline_store.dart';
import '../services/offline_sync_service.dart';
import '../theme/denupe_colors.dart';
import 'mis_denuncias_screen.dart';
import 'new_complaint_screen.dart';
import 'notifications_screen.dart';
import 'panel_municipal_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _index = 1;
  int _notificationsTick = 0;
  bool _isStaff = false;
  bool _online = true;
  int _pendingCount = 0;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    realtime.connect();
    notificationsTick.addListener(_onNotificationsTick);
    _loadProfile();
    _refreshConnectionAndSync();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      final connected = results.any((item) => item != ConnectivityResult.none);
      if (connected) {
        _refreshConnectionAndSync();
      } else if (mounted) {
        setState(() => _online = false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshConnectionAndSync();
  }

  Future<void> _refreshConnectionAndSync() async {
    final online = await api.isOnline(force: true);
    if (!mounted) return;
    setState(() => _online = online);
    if (online) {
      final result = await OfflineSyncService.instance.synchronizeOnEntry();
      if (!mounted) return;
      if (result.sent > 0 || result.failed > 0) {
        bumpNotificationsTick();
      }
      if (result.sent > 0 || result.failed > 0) {
        final message = result.failed > 0
            ? '${result.sent} enviada(s), ${result.failed} pendiente(s). Abre el detalle para conocer el motivo y corregirlo.'
            : result.sent == 1
                ? 'Tu denuncia se sincronizó correctamente.'
                : 'Se sincronizaron ${result.sent} denuncias correctamente.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    }
    final userId = api.currentUser?.id;
    final pending = userId == null ? 0 : OfflineStore.instance.pendingFor(userId).length;
    if (mounted) setState(() => _pendingCount = pending);
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await api.myProfile();
      if (!mounted) return;
      setState(() {
        _isStaff = profile.isFuncionario;
        // El trabajador entra directamente a su panel y no tiene bandeja personal.
        _index = _isStaff ? 0 : 1;
      });
    } catch (_) {
      // Sin rol conocido: no se muestra el panel.
    }
  }

  void _onNotificationsTick() {
    if (!mounted) return;
    setState(() => _notificationsTick = notificationsTick.value);
    _refreshPendingCount();
  }

  Future<void> _refreshPendingCount() async {
    final userId = api.currentUser?.id;
    final count = userId == null ? 0 : OfflineStore.instance.pendingFor(userId).length;
    if (mounted) setState(() => _pendingCount = count);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    notificationsTick.removeListener(_onNotificationsTick);
    realtime.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Seguro que quieres cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await api.signOut();
      // AuthGate regresa a login vía onAuthStateChange.
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo cerrar sesión')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('DenuPe', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          if (!_online || _pendingCount > 0)
            Container(
              width: double.infinity,
              color: DenuPeColors.warning.withValues(alpha: 0.13),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(_online ? Icons.cloud_upload_outlined : Icons.cloud_off_outlined,
                      color: DenuPeColors.warningText, size: 19),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      !_online
                          ? 'Sin conexión. Puedes crear denuncias y consultar información guardada.'
                          : '$_pendingCount denuncia(s) pendiente(s) de sincronización.',
                      style: const TextStyle(
                        color: DenuPeColors.warningText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: _isStaff
                  ? [
                      const PanelMunicipalScreen(),
                      NotificacionesScreen(tick: _notificationsTick, isStaff: true),
                      ProfileScreen(
                        onSignOut: _signOut,
                        onOpenNotifications: () => setState(() => _index = 1),
                      ),
                    ]
                  : [
                      NuevaDenunciaScreen(onCreated: () => setState(() => _index = 1)),
                      const MisDenunciasScreen(),
                      NotificacionesScreen(tick: _notificationsTick, isStaff: false),
                      ProfileScreen(
                        onSignOut: _signOut,
                        onOpenNotifications: () => setState(() => _index = 2),
                      ),
                    ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 70,
        backgroundColor: DenuPeColors.surface,
        indicatorColor: const Color(0xFFE3F2FD),
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: _isStaff
            ? const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Panel',
                ),
                NavigationDestination(
                  icon: Icon(Icons.notifications_outlined),
                  selectedIcon: Icon(Icons.notifications),
                  label: 'Notificaciones',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Perfil',
                ),
              ]
            : const [
                NavigationDestination(
                  icon: Icon(Icons.add_circle_outline),
                  selectedIcon: Icon(Icons.add_circle),
                  label: 'Nueva',
                ),
                NavigationDestination(
                  icon: Icon(Icons.list_alt_outlined),
                  selectedIcon: Icon(Icons.list_alt),
                  label: 'Mis denuncias',
                ),
                NavigationDestination(
                  icon: Icon(Icons.notifications_outlined),
                  selectedIcon: Icon(Icons.notifications),
                  label: 'Notificaciones',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Perfil',
                ),
              ],
      ),
    );
  }
}