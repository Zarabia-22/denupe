import 'package:flutter/material.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../services/offline_store.dart';
import '../theme/denupe_colors.dart';

class PendingComplaintEditScreen extends StatefulWidget {
  const PendingComplaintEditScreen({super.key, required this.pending});
  final Map<String, dynamic> pending;

  @override
  State<PendingComplaintEditScreen> createState() =>
      _PendingComplaintEditScreenState();
}

class _PendingComplaintEditScreenState extends State<PendingComplaintEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _address;
  late String? _categoryId;
  late String? _authorityId;
  late String? _originalAuthorityId;
  List<Category> _categories = [];
  List<Authority> _authorities = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.pending['title']?.toString() ?? '');
    _description = TextEditingController(text: widget.pending['description']?.toString() ?? '');
    _address = TextEditingController(text: widget.pending['address']?.toString() ?? '');
    _categoryId = widget.pending['category_id']?.toString();
    _authorityId = widget.pending['autoridad_id']?.toString();
    _originalAuthorityId = _authorityId;
    _loadCatalogs();
  }

  Future<void> _loadCatalogs() async {
    try {
      final values = await Future.wait([api.categories(), api.authorities()]);
      if (!mounted) return;
      setState(() {
        _categories = values[0] as List<Category>;
        _authorities = (values[1] as List<Authority>)
            .where((item) => item.isActive).toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categories = OfflineStore.instance.cachedCategories();
        _authorities = OfflineStore.instance.cachedAuthorities()
            .where((item) => item.isActive).toList();
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await OfflineStore.instance.updatePendingComplaint(
        widget.pending['id'].toString(),
        {
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
          'category_id': _categoryId,
          'autoridad_id': _authorityId,
          // Al cambiar la autoridad se descarta una ruta anterior no validada.
          'ruta_territorial_code': null,
          'district_ubigeo': null,
          if (_authorityId != _originalAuthorityId) ...{
            'entidad_publica_id': null,
            'entidad_publica_nombre': null,
          },
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron guardar los cambios: $error')),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DenuPeColors.background,
      appBar: AppBar(
        title: const Text('Editar denuncia pendiente'),
        backgroundColor: DenuPeColors.surface,
        foregroundColor: DenuPeColors.text,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: DenuPeColors.warning.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DenuPeColors.warning.withValues(alpha: .35)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_upload_outlined, color: DenuPeColors.warningText),
                  SizedBox(width: 10),
                  Expanded(child: Text(
                    'Los cambios se guardan en este dispositivo. Tus fotografías y videos se conservan; no necesitas adjuntarlos otra vez.',
                    style: TextStyle(color: DenuPeColors.warningText, height: 1.4),
                  )),
                ],
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Título'),
              validator: (value) => (value?.trim().length ?? 0) >= 5
                  ? null : 'Escribe al menos 5 caracteres.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLength: 2000,
              minLines: 4,
              maxLines: 7,
              decoration: const InputDecoration(labelText: 'Descripción'),
              validator: (value) => (value?.trim().length ?? 0) >= 10
                  ? null : 'Escribe al menos 10 caracteres.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _categories.any((item) => item.id == _categoryId) ? _categoryId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: _categories.map((item) => DropdownMenuItem(
                value: item.id, child: Text(item.name, overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: _saving ? null : (value) => setState(() => _categoryId = value),
              validator: (value) => value == null ? 'Selecciona una categoría.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(
                labelText: 'Dirección o referencia (opcional)',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _authorities.any((item) => item.id == _authorityId)
                  ? _authorityId : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Entidad receptora (opcional)',
                helperText: 'Puedes dejarla sin asignar; no bloquea el envío.',
              ),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('Por asignar')),
                ..._authorities.map((item) => DropdownMenuItem(
                  value: item.id, child: Text(item.nombre, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: _saving ? null : (value) => setState(() => _authorityId = value),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Guardando...' : 'Guardar cambios'),
              style: FilledButton.styleFrom(
                backgroundColor: DenuPeColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
