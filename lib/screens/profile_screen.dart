import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../theme/denupe_colors.dart';
import 'profile_edit_screen.dart';

/// Perfil ciudadano premium: identidad, accesos y detalle contextual.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.onSignOut, this.onOpenNotifications});

  final Future<void> Function()? onSignOut;
  final VoidCallback? onOpenNotifications;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _profile;
  List<Authority> _autoridades = [];
  bool _loading = true;
  bool _uploadingPhoto = false;
  String? _error;
  String? _avatarUrl;
  String _selectedSection = 'datos';

  @override
  void initState() {
    super.initState();
    profileTick.addListener(_onProfileChanged);
    _load();
  }

  @override
  void dispose() {
    profileTick.removeListener(_onProfileChanged);
    super.dispose();
  }

  void _onProfileChanged() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await api.myProfile();
      List<Authority> authorityRows = [];
      try {
        authorityRows = await authorities();
      } catch (_) {
        // El perfil personal debe mostrarse aunque falle el catálogo de entidades.
      }
      String? avatar;
      try {
        avatar = await api.profileAvatarUrl();
      } catch (_) {
        // Un error temporal de almacenamiento no debe ocultar el perfil.
      }
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _autoridades = authorityRows;
        _avatarUrl = avatar;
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

  Future<void> _edit() async {
    if (!await api.isOnline(force: true)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La actualización del perfil requiere conexión a Internet.')),
      );
      return;
    }
    Profile profile;
    try {
      profile = await api.myProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      if (mounted) _load();
      return;
    }
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProfileEditScreen(profile: profile)),
    );
    if (changed == true) _load();
  }

  Future<void> _changePhoto() async {
    if (_uploadingPhoto) return;
    if (!await api.isOnline(force: true)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Necesitas conexión a Internet para actualizar tu foto.')),
      );
      return;
    }
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (image == null) return;

    final bytes = await image.readAsBytes();
    final extension = image.name.toLowerCase().split('.').last;
    final mime = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    if (bytes.length > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La foto debe pesar como máximo 5 MB.')),
      );
      return;
    }

    setState(() => _uploadingPhoto = true);
    try {
      await api.uploadProfileAvatar(
        bytes: Uint8List.fromList(bytes),
        filename: image.name,
        contentType: mime,
      );
      final url = await api.profileAvatarUrl();
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto de perfil actualizada correctamente.')),
      );
      bumpProfileTick();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar la foto: $e')),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final profile = _profile;
    if (profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_off_outlined, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text('No se pudo cargar el perfil',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!, textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              FilledButton.tonal(onPressed: _load, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }

    final user = api.currentUser;
    final email = user?.email ?? '';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _identityHeader(profile, email, user?.emailVerified == true),
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 12),
            child: Text('Mi espacio',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
                    color: DenuPeColors.text)),
          ),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.48,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _sectionCard(
                id: 'datos',
                title: 'Mis datos',
                subtitle: 'Información personal',
                icon: Icons.person_outline_rounded,
                color: DenuPeColors.primary,
              ),
              _sectionCard(
                id: 'avisos',
                title: 'Notificaciones',
                subtitle: 'Avisos de tus denuncias',
                icon: Icons.notifications_none_rounded,
                color: DenuPeColors.warningText,
              ),
              _sectionCard(
                id: 'seguridad',
                title: 'Seguridad',
                subtitle: 'Estado de tu cuenta',
                icon: Icons.shield_outlined,
                color: DenuPeColors.accent,
              ),
              _sectionCard(
                id: 'aplicacion',
                title: 'Aplicación',
                subtitle: 'Información de DenuPe',
                icon: Icons.phone_iphone_rounded,
                color: DenuPeColors.primaryDark,
              ),
            ],
          ),
          const SizedBox(height: 18),
          _detailPanel(profile, email, user?.emailVerified == true),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Cerrar sesión'),
            style: OutlinedButton.styleFrom(
              foregroundColor: DenuPeColors.error,
              side: const BorderSide(color: DenuPeColors.error),
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identityHeader(Profile profile, String email, bool verified) {
    final title = (profile.fullName ?? '').trim().isNotEmpty
        ? profile.fullName!.trim()
        : 'Completa tu nombre';
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [DenuPeColors.primary, DenuPeColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      child: Column(
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('MI PERFIL',
                style: TextStyle(color: Colors.white70, fontSize: 11,
                    fontWeight: FontWeight.w700, letterSpacing: 1.3)),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: DenuPeColors.surface,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: DenuPeColors.primary.withValues(alpha: 0.12),
                      child: _avatarUrl == null
                          ? Text(_initials(profile.fullName ?? email),
                              style: const TextStyle(color: DenuPeColors.primary,
                                  fontSize: 23, fontWeight: FontWeight.w800))
                          : ClipOval(
                              child: Image.network(
                                _avatarUrl!,
                                width: 68,
                                height: 68,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(_initials(profile.fullName ?? email),
                                      style: const TextStyle(color: DenuPeColors.primary,
                                          fontSize: 23, fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ),
                    ),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Material(
                        color: DenuPeColors.warning,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _uploadingPhoto ? null : _changePhoto,
                          child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: _uploadingPhoto
                                ? const SizedBox(width: 15, height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.camera_alt_rounded,
                                    size: 15, color: DenuPeColors.text),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17,
                              fontWeight: FontWeight.w800, color: DenuPeColors.text)),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(email, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            verified ? Icons.verified_rounded : Icons.info_outline_rounded,
                            size: 15,
                            color: verified ? DenuPeColors.accent : DenuPeColors.warningText,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              verified ? 'Correo verificado' : 'Correo sin verificar',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                                  color: verified ? DenuPeColors.accent : DenuPeColors.warningText),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar datos',
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined, color: DenuPeColors.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, size: 13, color: Colors.white70),
              SizedBox(width: 5),
              Text('Tu información personal está protegida',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final selected = _selectedSection == id;
    return Material(
      color: selected ? color.withValues(alpha: 0.08) : DenuPeColors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => setState(() => _selectedSection = id),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.55) : DenuPeColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800,
                      fontSize: 13, color: DenuPeColors.text)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailPanel(Profile profile, String email, bool verified) {
    final titles = {
      'datos': 'Mis datos personales',
      'avisos': 'Centro de notificaciones',
      'seguridad': 'Seguridad de la cuenta',
      'aplicacion': 'Acerca de DenuPe',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DenuPeColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: DenuPeColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titles[_selectedSection]!,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                  color: DenuPeColors.text)),
          const SizedBox(height: 12),
          if (_selectedSection == 'datos') ...[
            _infoRow(Icons.badge_outlined, 'DNI', profile.dni),
            _infoRow(Icons.phone_outlined, 'Teléfono', profile.phone),
            _infoRow(Icons.location_on_outlined, 'Distrito', profile.district),
            if (profile.isFuncionario)
              _infoRow(Icons.account_balance_outlined, 'Entidad',
                  authorityNameOf(_autoridades, profile.autoridadId)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar mis datos'),
              ),
            ),
          ] else if (_selectedSection == 'avisos') ...[
            const _DetailMessage(
              icon: Icons.notifications_active_outlined,
              text: 'Consulta los avisos sobre la recepción, sincronización y avance de tus denuncias.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.onOpenNotifications,
                icon: const Icon(Icons.notifications_outlined, size: 18),
                label: const Text('Ver notificaciones'),
              ),
            ),
          ] else if (_selectedSection == 'seguridad') ...[
            _infoRow(Icons.email_outlined, 'Correo', email.isEmpty ? null : email),
            _infoRow(Icons.verified_user_outlined, 'Verificación',
                verified ? 'Correo verificado' : 'Pendiente de verificación'),
            const _DetailMessage(
              icon: Icons.lock_outline_rounded,
              text: 'Tu sesión se gestiona mediante autenticación segura. No compartas tus credenciales.',
            ),
          ] else ...[
            const _DetailMessage(
              icon: Icons.shield_outlined,
              text: 'DenuPe es una plataforma ciudadana para registrar denuncias, adjuntar evidencias y consultar su seguimiento.',
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Icon(Icons.phone_iphone_rounded, color: DenuPeColors.primary, size: 19),
                SizedBox(width: 8),
                Text('DenuPe · Aplicación móvil',
                    style: TextStyle(fontWeight: FontWeight.w700,
                        color: DenuPeColors.text, fontSize: 13)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String? value) {
    final display = value == null || value.trim().isEmpty
        ? 'Completar información'
        : value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: DenuPeColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                const SizedBox(height: 2),
                Text(display, style: TextStyle(fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: value == null || value.trim().isEmpty
                        ? Colors.grey.shade500 : DenuPeColors.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailMessage extends StatelessWidget {
  const _DetailMessage({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: DenuPeColors.accent, size: 21),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 12,
              height: 1.45, color: Colors.grey.shade700)),
        ),
      ],
    );
  }
}

String _initials(String value) {
  final words = value.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return (words.first.substring(0, 1) + words.last.substring(0, 1)).toUpperCase();
}
