import 'package:flutter/material.dart';

import '../theme/denupe_colors.dart';
import '../widgets/location_preview.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../services/app_scope.dart';
import '../services/offline_store.dart';
import '../services/ai_category_service.dart';
import '../services/ai_review_service.dart';
import 'complaint_confirmation_screen.dart';
import 'profile_edit_screen.dart';

class NuevaDenunciaScreen extends StatefulWidget {
  const NuevaDenunciaScreen({
    super.key,
    this.onCreated,
    this.pendingComplaint,
  });

  final VoidCallback? onCreated;
  final Map<String, dynamic>? pendingComplaint;

  bool get _isEditing => pendingComplaint != null;

  @override
  State<NuevaDenunciaScreen> createState() => _NuevaDenunciaScreenState();
}

class _NuevaDenunciaScreenState extends State<NuevaDenunciaScreen> {
  bool get _isEditing => widget.pendingComplaint != null;
  static const int _maxMedia = 5;
  static const int _maxMediaBytes = 50 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _picker = ImagePicker();
  final _titleFocus = FocusNode();
  final _descriptionFocus = FocusNode();
  final _addressFocus = FocusNode();
  int _activeStep = 0;
  final Set<int> _completedSteps = <int>{};

  void _setStep(int step) {
    if (_activeStep != step && mounted) setState(() => _activeStep = step);
  }

  void _completeStep(int step) {
    if (!mounted) return;
    setState(() {
      _completedSteps.add(step);
      _activeStep = step;
    });
  }

  bool get _dataStepIsValid {
    final hasValidText = _title.text.trim().length >= 5 &&
        _description.text.trim().length >= 10;
    final hasCategory = _categoryId != null &&
        _cats.any((category) => category.id == _categoryId);
    return hasValidText && hasCategory && _profileComplete;
  }

  bool get _locationStepIsValid {
    final hasGps = _latitude != null && _longitude != null;
    return hasGps || _address.text.trim().length >= 5;
  }

  void _syncDataProgress() => _syncStepProgress(0, _dataStepIsValid);

  void _syncLocationProgress() =>
      _syncStepProgress(1, _locationStepIsValid);

  void _syncStepProgress(int step, bool isValid) {
    if (!mounted) return;
    final alreadyCompleted = _completedSteps.contains(step);
    if (alreadyCompleted == isValid) return;
    setState(() {
      if (isValid) {
        _completedSteps.add(step);
      } else {
        _completedSteps.remove(step);
      }
    });
  }
  String? _categoryId;
  String? _suggestedCategoryId;
  bool _suggestingAi = false;
  bool _reviewingAi = false;
  AiReviewResult? _reviewResult;
  String? _error;
  bool _loading = false;
  bool _loadingPendingMedia = false;
  double? _latitude;
  double? _longitude;
  List<Category> _cats = [];
  Profile? _profile;
  final List<ComplaintAttachment> _media = [];

  @override
  void initState() {
    super.initState();
    profileTick.addListener(_onProfileChanged);
    final pending = widget.pendingComplaint;
    if (pending != null) {
      _title.text = pending['title']?.toString() ?? '';
      _description.text = pending['description']?.toString() ?? '';
      _address.text = pending['address']?.toString() ?? '';
      _categoryId = pending['category_id']?.toString();
      _latitude = (pending['latitude'] as num?)?.toDouble();
      _longitude = (pending['longitude'] as num?)?.toDouble();
      _loadingPendingMedia = true;
      _loadPendingMedia(pending['id'].toString());
    }
    _loadCategories();
    _title.addListener(_invalidateSuggestion);
    _description.addListener(_invalidateSuggestion);
    _title.addListener(_invalidateReview);
    _description.addListener(_invalidateReview);
    _address.addListener(_invalidateReview);
    _title.addListener(_syncDataProgress);
    _description.addListener(_syncDataProgress);
    _address.addListener(_syncLocationProgress);
  }

  @override
  void dispose() {
    profileTick.removeListener(_onProfileChanged);
    _title.removeListener(_invalidateSuggestion);
    _description.removeListener(_invalidateSuggestion);
    _title.removeListener(_invalidateReview);
    _description.removeListener(_invalidateReview);
    _address.removeListener(_invalidateReview);
    _title.removeListener(_syncDataProgress);
    _description.removeListener(_syncDataProgress);
    _address.removeListener(_syncLocationProgress);
    _title.dispose();
    _description.dispose();
    _address.dispose();
    _titleFocus.dispose();
    _descriptionFocus.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  void _onProfileChanged() {
    if (mounted) _refreshProfile();
  }

  Future<void> _refreshProfile() async {
    try {
      final profile = await api.myProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
      _syncDataProgress();
    } catch (_) {
      // Se conserva la información actual y se permite reintentar después.
    }
  }

  Future<void> _loadPendingMedia(String id) async {
    try {
      final attachments = await OfflineStore.instance.allAttachmentsFor(id);
      if (!mounted) return;
      setState(() {
        _media
          ..clear()
          ..addAll(attachments);
        _loadingPendingMedia = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loadingPendingMedia = false);
        _showMessage('No se pudieron recuperar todas las evidencias: $error');
      }
    }
  }

  Future<void> _loadCategories() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([categories(), api.myProfile()]);
      final list = results[0] as List<Category>;
      final profile = results[1] as Profile;
      if (!mounted) return;
      setState(() {
        _cats = list;
        _profile = profile;
        _loading = false;
      });
      if (_categoryId == null && list.isNotEmpty) {
        setState(() => _categoryId = list.first.id);
      } else if (_categoryId != null &&
          !list.any((item) => item.id == _categoryId) &&
          list.isNotEmpty) {
        setState(() => _categoryId = list.first.id);
      }
      _syncDataProgress();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  bool get _profileComplete {
    final p = _profile;
    if (p == null) return false;
    return _notBlank(p.fullName) && _notBlank(p.dni) && _notBlank(p.phone);
  }

  static bool _notBlank(String? v) => v != null && v.trim().isNotEmpty;

  Future<void> _editProfile() async {
    // Obtener la versión más reciente evita abrir un formulario con DNI o
    // teléfono vacíos si estos se guardaron desde otra pantalla.
    Profile p;
    try {
      p = await api.myProfile();
      if (!mounted) return;
      setState(() => _profile = p);
    } catch (_) {
      _showMessage('No se pudo actualizar tu perfil. Inténtalo nuevamente.');
      return;
    }
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProfileEditScreen(profile: p)),
    );
    if (changed == true) {
      await _refreshProfile();
    }
  }

  Future<void> _captureLocation() async {
    _setStep(1);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showMessage('El servicio de ubicación está desactivado');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMessage('Permiso de ubicación no concedido');
        return;
      }
      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _reviewResult = null;
      });
      _syncLocationProgress();
      _setStep(1);
      _showMessage('Ubicación capturada');
    } catch (_) {
      _showMessage('No se pudo obtener la ubicación');
    }
  }

  Future<void> _pickImage() async {
    _completeStep(2);
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 85,
    );
    await _addMedia(file, 'image');
  }

  Future<void> _pickVideo() async {
    _completeStep(2);
    final file = await _picker.pickVideo(source: ImageSource.gallery);
    await _addMedia(file, 'video');
  }

  Future<void> _addMedia(XFile? file, String mediaType) async {
    if (file == null || !mounted) return;
    if (_media.length >= _maxMedia) {
      _showMessage('Máximo $_maxMedia adjuntos por denuncia');
      return;
    }
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxMediaBytes) {
        _showMessage('El archivo supera el límite de 50 MB');
        return;
      }
      setState(() {
        _reviewResult = null;
        _media.add(ComplaintAttachment(
          name: file.name,
          mediaType: mediaType,
          bytes: bytes,
          contentType: _mimeFromName(file.name, mediaType),
        ));
      });
    } catch (_) {
      _showMessage('No se pudo leer el archivo seleccionado');
    }
  }

  void _removeMedia(int index) {
    _setStep(2);
    setState(() {
      _media.removeAt(index);
      _reviewResult = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      _setStep(0);
      _syncDataProgress();
      return;
    }
    if (!_profileComplete) {
      _showMessage('Completa tu DNI y teléfono en tu perfil para enviar la denuncia');
      return;
    }
    final categoryId = _categoryId;
    if (categoryId == null) {
      _showMessage('Selecciona una categoría');
      _syncDataProgress();
      return;
    }
    _syncDataProgress();
    setState(() {
      _activeStep = 3;
      _completedSteps.add(3);
    });
    final submitted = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ComplaintConfirmationScreen(
          categoryId: categoryId,
          title: _title.text.trim(),
          description: _description.text.trim(),
          address: _address.text.trim().isEmpty ? null : _address.text.trim(),
          latitude: _latitude,
          longitude: _longitude,
          media: List<ComplaintAttachment>.of(_media),
          categories: _cats,
          district: _profile?.district,
          pendingComplaint: widget.pendingComplaint,
        ),
      ),
    );
    if (submitted == null || !mounted) return;
    if (_isEditing) {
      Navigator.of(context).pop(submitted == 'updated');
      return;
    }
    bumpNotificationsTick();
    _media.clear();
    _title.clear();
    _description.clear();
    _address.clear();
    setState(() {
      _latitude = null;
      _longitude = null;
      _completedSteps.clear();
      _activeStep = 0;
      _suggestedCategoryId = null;
      _reviewResult = null;
    });
    _showMessage(submitted == 'pending'
        ? 'Denuncia guardada en este dispositivo. Se enviará automáticamente cuando recuperes la conexión.'
        : 'Denuncia enviada. ¡Gracias por reportar!');
    widget.onCreated?.call();
  }

  void _invalidateSuggestion() {
    // Una predicción anterior ya no corresponde al texto editado.
    if (_suggestedCategoryId != null && mounted) {
      setState(() => _suggestedCategoryId = null);
    }
  }

  static String _normalizeCategory(String value) {
    return value.toLowerCase().trim()
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöô]'), 'o')
        .replaceAll(RegExp(r'[úùüû]'), 'u')
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  }

  Category? _matchingCategory(String label) {
    final prediction = _normalizeCategory(label);
    final aliases = <String, List<String>>{
      'alumbrado': ['alumbrado', 'iluminacion publica'],
      'limpieza': ['limpieza', 'residuos solidos', 'basura'],
      'seguridad': ['seguridad', 'serenazgo', 'delincuencia'],
      'ruido': ['ruido', 'contaminacion sonora'],
    };
    final keywords = aliases[prediction] ?? <String>[prediction];
    final matches = _cats.where((c) {
      final name = _normalizeCategory(c.name);
      final code = _normalizeCategory(c.code);
      return name == prediction || code == prediction ||
          keywords.any((keyword) =>
              name == keyword || code == keyword ||
              name.contains(keyword) || code.contains(keyword));
    }).toList();

    // Si hay dos categorías parecidas, no elegimos una arbitrariamente.
    return matches.length == 1 ? matches.single : null;
  }

  Future<void> _showAiLoadingDialog() async {
    if (_suggestingAi || _reviewingAi) return;
    final title = _title.text.trim();
    final description = _description.text.trim();
    if (title.length < 5 || description.length < 10) {
      _showMessage('Completa el título y la descripción antes de solicitar una sugerencia.');
      return;
    }
    if (_cats.isEmpty) {
      _showMessage('No hay categorías disponibles para sugerir.');
      return;
    }
    if (!await api.isOnline(force: true)) {
      _showMessage('La sugerencia de categoría requiere conexión a Internet. Puedes elegirla manualmente.');
      return;
    }
    setState(() {
      _suggestingAi = true;
      _suggestedCategoryId = null;
    });

    // Conserva la interfaz de carga ya diseñada, sin espera simulada.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AiSuggestionLoadingDialog(),
    );

    AiCategorySuggestion? result;
    String? error;
    try {
      result = await AiCategoryService().sugerirCategoria(
        titulo: title,
        descripcion: description,
      );
    } on AiCategoryException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo obtener la sugerencia. Puedes elegir la categoría manualmente.';
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() => _suggestingAi = false);
      }
    }
    if (!mounted) return;
    if (error != null) {
      _showMessage(error);
      return;
    }
    if (title != _title.text.trim() || description != _description.text.trim()) {
      _showMessage('El texto cambió durante el análisis. Solicita una nueva sugerencia.');
      return;
    }
    if (result?.sugerida != true || result?.categoria == null) {
      _showMessage(result?.motivo ?? 'La IA no encontró una categoría. Elige una manualmente.');
      return;
    }
    final category = _matchingCategory(result!.categoria!);
    if (category == null) {
      _showMessage('La categoría sugerida no coincide con una única categoría disponible. Selecciónala manualmente.');
      return;
    }
    setState(() => _suggestedCategoryId = category.id);
  }


  void _invalidateReview() {
    if (_reviewResult != null && mounted) setState(() => _reviewResult = null);
  }

  Future<void> _reviewWithAi() async {
    if (_reviewingAi || _suggestingAi) return;
    if (!_formKey.currentState!.validate()) {
      _setStep(0);
      return;
    }
    final category = _cats.where((item) => item.id == _categoryId).firstOrNull;
    if (category == null) {
      _showMessage('Selecciona una categoría antes de revisar la denuncia.');
      return;
    }
    final title = _title.text.trim();
    final description = _description.text.trim();
    final photos = _media.where((item) =>
      item.mediaType == 'image' &&
      item.bytes.length <= 3 * 1024 * 1024 &&
      const ['image/jpeg', 'image/png', 'image/webp'].contains(item.contentType)
    ).take(4).toList();
    final addressSnapshot = _address.text.trim();
    final latitudeSnapshot = _latitude;
    final longitudeSnapshot = _longitude;
    final photoSnapshot = photos.map((item) => item.name).join('|');
    final location = _address.text.trim().isNotEmpty
        ? _address.text.trim()
        : (_latitude != null && _longitude != null
            ? 'Latitud ' + _latitude!.toStringAsFixed(5) +
                ', longitud ' + _longitude!.toStringAsFixed(5)
            : null);
    
    if (!await api.isOnline(force: true)) {
      _showMessage('La revisión con IA requiere conexión a Internet. Puedes continuar con el registro.');
      return;
    }

    setState(() { _reviewingAi = true; _reviewResult = null; });
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AiReviewLoadingDialog(),
    );

    AiReviewResult? result;
    String? error;
    try {
      result = await AiReviewService().revisarDenuncia(
        titulo: title,
        descripcion: description,
        categoria: category.name,
        ubicacion: location,
        adjuntos: photos,
      );
    } on AiReviewException catch (exception) {
      error = exception.message;
    } catch (_) {
      error = 'No se pudo revisar la denuncia. Puedes continuar con el registro.';
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() => _reviewingAi = false);
      }
    }
    if (!mounted) return;
    if (error != null) { _showMessage(error); return; }
    final currentPhotoSnapshot = _media.where((item) =>
      item.mediaType == 'image' &&
      item.bytes.length <= 3 * 1024 * 1024 &&
      const ['image/jpeg', 'image/png', 'image/webp'].contains(item.contentType)
    ).take(4).map((item) => item.name).join('|');
    if (title != _title.text.trim() || description != _description.text.trim() ||
        category.id != _categoryId || addressSnapshot != _address.text.trim() ||
        latitudeSnapshot != _latitude || longitudeSnapshot != _longitude ||
        photoSnapshot != currentPhotoSnapshot) {
      _showMessage('La denuncia cambió durante el análisis. Vuelve a ejecutar la revisión.');
      return;
    }
    final review = result;
    if (review == null) {
      _showMessage('No se recibió un resultado de revisión. Puedes continuar.');
      return;
    }
    setState(() => _reviewResult = review);
    if (_media.any((item) => item.mediaType == 'image') && photos.isEmpty) {
      _showMessage('No se enviaron fotografías por superar el límite de formato o tamaño. Se revisó el texto.');
    }
    await _showAiReviewResult(review);
  }

  Future<void> _showAiReviewResult(AiReviewResult result) async {
    final suggestion = result.imageDescriptionSuggestion;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.88,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const Icon(Icons.document_scanner_outlined, color: DenuPeColors.primary),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Revisión inteligente', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
                  IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                ]),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: result.status == 'correcta'
                        ? DenuPeColors.success.withValues(alpha: 0.10)
                        : DenuPeColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(result.status == 'correcta' ? 'Tu denuncia está bien encaminada' : 'Hay aspectos que podrías mejorar', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(result.summary),
                  ]),
                ),
                if (result.correctAspects.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Aspectos correctos', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...result.correctAspects.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.check_circle_outline, color: DenuPeColors.success, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(item)),
                    ]),
                  )),
                ],
                if (result.observations.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Observaciones y recomendaciones', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...result.observations.map((item) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: DenuPeColors.warning.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(item.message, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(item.recommendation, style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  )),
                ],
                if (suggestion != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: DenuPeColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: DenuPeColors.primary.withValues(alpha: 0.25)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Row(children: [
                        Icon(Icons.auto_awesome, color: DenuPeColors.primary),
                        SizedBox(width: 8),
                        Expanded(child: Text('Descripción sugerida a partir de la fotografía', style: TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                      const SizedBox(height: 8),
                      Text(suggestion),
                      const SizedBox(height: 12),
                      if (suggestion.length <= 500)
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _description.value = TextEditingValue(
                              text: suggestion,
                              selection: TextSelection.collapsed(offset: suggestion.length),
                            );
                            _descriptionFocus.requestFocus();
                            _showMessage('Se actualizó la descripción. Revisa el texto antes de continuar.');
                          },
                          icon: const Icon(Icons.edit_note),
                          label: const Text('Usar sugerencia para mejorar descripción'),
                        )
                      else
                        const Text('La propuesta supera el límite de 500 caracteres. Puedes tomarla como referencia y editar tu descripción manualmente.'),
                    ]),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('No se generó una descripción basada en imágenes. Puedes conservar tu texto actual.', style: Theme.of(context).textTheme.bodySmall),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Volver a mi denuncia')),
                const SizedBox(height: 6),
                Text('La revisión es opcional. Tú decides qué recomendaciones aplicar y puedes continuar con el registro.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey.shade600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _acceptAiSuggestion() {
    final suggestion = _suggestedCategoryId;
    if (suggestion == null) return;
    setState(() {
      _categoryId = suggestion;
      _suggestedCategoryId = null;
      _reviewResult = null;
    });
    _showMessage('Categoría sugerida seleccionada');
  }

  void _resetNewComplaintForm() {
    _formKey.currentState?.reset();
    _title.clear();
    _description.clear();
    _address.clear();
    setState(() {
      _categoryId = _cats.isEmpty ? null : _cats.first.id;
      _suggestedCategoryId = null;
      _suggestingAi = false;
      _reviewingAi = false;
      _reviewResult = null;
      _latitude = null;
      _longitude = null;
      _media.clear();
      _completedSteps.clear();
      _activeStep = 0;
      _error = null;
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<Widget> _buildContactSection() {
    final p = _profile!;
    final email = api.currentUser?.email;
    final complete = _profileComplete;
    return [
      Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.shade300),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.badge_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Datos del denunciante',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Se toman automáticamente de tu perfil.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 8),
              _ContactRow(label: 'Nombre', value: p.fullName),
              _ContactRow(label: 'DNI', value: p.dni),
              _ContactRow(label: 'Correo', value: email),
              _ContactRow(label: 'Teléfono', value: p.phone),
              if (!complete) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: DenuPeColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: DenuPeColors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Completa tu DNI y teléfono en tu perfil para '
                        'poder enviar la denuncia.',
                      ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: _editProfile,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Actualizar mi perfil'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _buildMediaRow() {
    return [
      SizedBox(
        height: 88,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          shrinkWrap: true,
          itemCount: _media.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = _media[index];
            return _PendingMediaTile(
              media: item,
              onRemove: () => _removeMedia(index),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadingPendingMedia) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            const Text('No se pudieron cargar las categorías', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _loadCategories,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        // El indicador permanece visible mientras el formulario se desplaza.
        Material(
          color: DenuPeColors.surface,
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: _ComplaintSteps(
              activeStep: _activeStep,
              completedSteps: _completedSteps,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._buildContactSection(),
              TextFormField(
                controller: _title,
                focusNode: _titleFocus,
                decoration: const InputDecoration(labelText: 'Título de la denuncia *', hintText: 'Escribe un título breve', prefixIcon: Icon(Icons.edit_outlined)),
                maxLength: 100,
                validator: (v) => v == null || v.trim().length < 5 ? 'Escribe al menos 5 caracteres' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                focusNode: _descriptionFocus,
                decoration: const InputDecoration(labelText: 'Descripción *', hintText: 'Describe la situación...', alignLabelWithHint: true, prefixIcon: Icon(Icons.description_outlined)),
                maxLength: 500,
                minLines: 3,
                maxLines: 5,
                validator: (v) => v == null || v.trim().length < 10 ? 'Escribe al menos 10 caracteres' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(_categoryId),
                initialValue: _categoryId,
                decoration: const InputDecoration(
                  labelText: 'Categoría *',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: _cats
                    .map((c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(c.name),
                        ))
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _categoryId = v;
                    _suggestedCategoryId = null;
                    _reviewResult = null;
                  });
                  _syncDataProgress();
                },
                validator: (v) => v == null ? 'Selecciona una categoría' : null,
              ),
              const SizedBox(height: 12),
              // HU-IA01: sugerencia real mediante el servicio Python + FastAPI.
              // La categoría no cambia hasta que el usuario la acepte.
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _suggestingAi || _reviewingAi ? null : _showAiLoadingDialog,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Sugerir categoría con IA'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    alignment: Alignment.center,
                  ),
                ),
              ),
              if (_suggestedCategoryId != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: DenuPeColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: DenuPeColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.auto_awesome_outlined,
                              color: DenuPeColors.primary),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Categoría sugerida por IA',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _cats
                            .where((c) => c.id == _suggestedCategoryId)
                            .map((c) => c.name)
                            .firstOrNull ?? 'Categoría no disponible',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Esta es una sugerencia. Tú decides si usarla.',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _acceptAiSuggestion,
                            icon: const Icon(Icons.check),
                            label: const Text('Usar sugerencia'),
                          ),
                          OutlinedButton(
                            onPressed: _showAiLoadingDialog,
                            child: const Text('Volver a sugerir'),
                          ),
                          TextButton(
                            onPressed: () => setState(
                              () => _suggestedCategoryId = null,
                            ),
                            child: const Text('Ignorar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text('Ubicación', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _setStep(1),
                child: LocationPreview(
                  latitude: _latitude,
                  longitude: _longitude,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _captureLocation,
                icon: const Icon(Icons.my_location),
                label: const Text('Usar mi ubicación actual'),
              ),
              if (_latitude != null && _longitude != null)
                Text('Lat: ${_latitude!.toStringAsFixed(5)}, Lng: ${_longitude!.toStringAsFixed(5)}',
                    style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                focusNode: _addressFocus,
                decoration: const InputDecoration(
                  labelText: 'Dirección referencial (opcional)',
                  hintText: 'Ej. Av. Los Olivos 123',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 24),
              Text('Adjuntos', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                'Añade fotos o videos para describir mejor el problema.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 8),
              if (_media.isNotEmpty) ..._buildMediaRow(),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Foto'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickVideo,
                      icon: const Icon(Icons.videocam_outlined),
                      label: const Text('Video'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DenuPeColors.warning.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: DenuPeColors.warning.withValues(alpha: 0.35)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.document_scanner_outlined, color: DenuPeColors.warning),
                    SizedBox(width: 8),
                    Expanded(child: Text('Revisión inteligente de denuncia', style: TextStyle(fontWeight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 6),
                  Text('Comprueba la claridad de tu descripción, la categoría, la ubicación y las fotografías antes de continuar.', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    onPressed: _reviewingAi || _suggestingAi ? null : _reviewWithAi,
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(_reviewResult == null ? 'Revisar denuncia con IA' : 'Volver a revisar denuncia'),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  )),
                  if (_reviewResult != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.check_circle, color: DenuPeColors.success, size: 18),
                      const SizedBox(width: 6),
                      Expanded(child: Text('Revisión completada · ' + (_reviewResult!.status == 'correcta' ? 'Sin observaciones importantes' : 'Hay recomendaciones disponibles'), style: Theme.of(context).textTheme.bodySmall)),
                    ]),
                    TextButton.icon(onPressed: () => _showAiReviewResult(_reviewResult!), icon: const Icon(Icons.visibility_outlined), label: const Text('Ver resultado de revisión')),
                  ],
                  const SizedBox(height: 4),
                  Text('Opcional: puedes continuar aunque no realices la revisión o decidas no aplicar las sugerencias.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey.shade700)),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [Expanded(child: OutlinedButton(
                onPressed: _isEditing
                    ? () => Navigator.of(context).pop(false)
                    : _resetNewComplaintForm,
                child: const Text('Cancelar'),
              )),
 const SizedBox(width: 8), Expanded(child: FilledButton.icon(
                onPressed: !_profileComplete ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Siguiente'),
              ))]),
              if (!_profileComplete) ...[
                const SizedBox(height: 8),
                Text(
                  'Para enviar la denuncia completa tu DNI y teléfono en tu perfil.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Colors.grey.shade600),
                ),
              ],
            ],
          ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Diálogo de carga real; se cierra cuando termina la solicitud HTTP.
class _AiSuggestionLoadingDialog extends StatelessWidget {
  const _AiSuggestionLoadingDialog();

  @override
  Widget build(BuildContext context) {
    return const PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Sugerencia con IA'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Analizando título y descripción'),
            SizedBox(height: 16),
            LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

/// Mantiene la misma identidad visual que las sugerencias de categoría y entidad.
class _AiReviewLoadingDialog extends StatelessWidget {
  const _AiReviewLoadingDialog();

  @override
  Widget build(BuildContext context) {
    return const PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Revisión con IA'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Analizando tu denuncia...'),
            SizedBox(height: 16),
            LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

/// Archivo elegido que se subirá junto con la denuncia.
class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final has = value != null && value!.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              has ? value!.trim() : 'No registrado',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: has ? null : Colors.orange.shade800,
                fontStyle: has ? FontStyle.normal : FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingMediaTile extends StatelessWidget {
  const _PendingMediaTile({required this.media, required this.onRemove});

  final ComplaintAttachment media;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final Widget preview = media.mediaType == 'image'
        ? Image.memory(media.bytes, fit: BoxFit.cover, width: 96, height: 88)
        : Container(
            width: 96,
            height: 88,
            color: Colors.black87,
            child: const Icon(Icons.videocam, color: Colors.white, size: 32),
          );
    return SizedBox(
      width: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: preview,
          ),
          Positioned(
            top: 2,
            right: 2,
            child: InkWell(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.white, size: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _mimeFromName(String filename, String mediaType) {
  final ext = filename.toLowerCase();
  if (ext.endsWith('.png')) return 'image/png';
  if (ext.endsWith('.gif')) return 'image/gif';
  if (ext.endsWith('.webp')) return 'image/webp';
  if (mediaType == 'image') return 'image/jpeg';
  if (ext.endsWith('.mov')) return 'video/quicktime';
  if (ext.endsWith('.webm')) return 'video/webm';
  if (ext.endsWith('.3gp')) return 'video/3gpp';
  if (ext.endsWith('.m4v')) return 'video/x-m4v';
  if (ext.endsWith('.avi')) return 'video/x-msvideo';
  return 'video/mp4';
}
class _ComplaintSteps extends StatelessWidget {
  const _ComplaintSteps({
    required this.activeStep,
    required this.completedSteps,
  });

  final int activeStep;
  final Set<int> completedSteps;

  @override
  Widget build(BuildContext context) {
    const steps = ['Datos', 'Ubicación', 'Evidencia', 'Revisar'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < steps.length; index++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: index == activeStep
                        ? DenuPeColors.primary
                        : completedSteps.contains(index)
                            ? DenuPeColors.success
                            : DenuPeColors.surface,
                    border: Border.all(
                      color: index == activeStep
                          ? DenuPeColors.primary
                          : completedSteps.contains(index)
                              ? DenuPeColors.success
                              : DenuPeColors.border,
                      width: 1.5,
                    ),
                  ),
                  child: completedSteps.contains(index)
                      ? const Icon(Icons.check, size: 15, color: DenuPeColors.surface)
                      : Text('${index + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: index == activeStep
                          ? FontWeight.bold : FontWeight.normal,
                      color: index == activeStep
                          ? DenuPeColors.surface : DenuPeColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(steps[index],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: index == activeStep
                        ? DenuPeColors.primary
                        : completedSteps.contains(index)
                            ? DenuPeColors.success
                            : DenuPeColors.text,
                    fontWeight: index == activeStep || completedSteps.contains(index)
                        ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          if (index < steps.length - 1)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 2,
                  color: completedSteps.contains(index)
                      ? DenuPeColors.success
                      : DenuPeColors.border,
                ),
              ),
            ),
        ],
      ],
    );
  }
}
