import '../models.dart';
import '../services/app_scope.dart';
import '../services/denupe_api.dart';

class AiReviewObservation {
  const AiReviewObservation({
    required this.type,
    required this.field,
    required this.message,
    required this.recommendation,
    required this.severity,
  });

  final String type;
  final String field;
  final String message;
  final String recommendation;
  final String severity;

  factory AiReviewObservation.fromJson(Map<String, dynamic> json) {
    return AiReviewObservation(
      type: json['tipo']?.toString() ?? 'claridad',
      field: json['campo']?.toString() ?? 'descripcion',
      message: json['mensaje']?.toString() ?? '',
      recommendation: json['recomendacion']?.toString() ?? '',
      severity: json['severidad']?.toString() ?? 'media',
    );
  }
}

class AiReviewResult {
  const AiReviewResult({
    required this.status,
    required this.summary,
    required this.descriptionQuality,
    required this.observations,
    required this.correctAspects,
    required this.canContinue,
    this.imageDescriptionSuggestion,
  });

  final String status;
  final String summary;
  final String descriptionQuality;
  final List<AiReviewObservation> observations;
  final List<String> correctAspects;
  final bool canContinue;
  final String? imageDescriptionSuggestion;

  factory AiReviewResult.fromJson(Map<String, dynamic> json) {
    final rawObservations = json['observaciones'];
    final rawCorrect = json['aspectos_correctos'];
    final suggestion = json['recomendacion_descripcion_imagen']?.toString();
    return AiReviewResult(
      status: json['estado_revision']?.toString() ?? 'informacion_insuficiente',
      summary: json['resumen']?.toString() ?? 'No se recibió un resumen de la revisión.',
      descriptionQuality: json['calidad_descripcion']?.toString() ?? 'regular',
      observations: rawObservations is List
          ? rawObservations
              .whereType<Map>()
              .map((item) => AiReviewObservation.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const [],
      correctAspects: rawCorrect is List
          ? rawCorrect.map((item) => item.toString()).toList()
          : const [],
      canContinue: json['puede_continuar'] == true,
      imageDescriptionSuggestion:
          suggestion == null || suggestion.trim().isEmpty ? null : suggestion.trim(),
    );
  }

  bool get hasDescriptionSuggestion =>
      imageDescriptionSuggestion != null && imageDescriptionSuggestion!.isNotEmpty;
}

/// Consume la revisión HU-IA03 a través del proxy autenticado del backend DenuPe.
class AiReviewService {
  Future<AiReviewResult> revisarDenuncia({
    required String titulo,
    required String descripcion,
    required String categoria,
    String? ubicacion,
    List<ComplaintAttachment> adjuntos = const [],
  }) async {
    try {
      final data = await api.aiReviewComplaint(
        title: titulo,
        description: descripcion,
        category: categoria,
        location: ubicacion,
        media: adjuntos,
      );
      return AiReviewResult.fromJson(data);
    } on DenupeApiException catch (error) {
      throw AiReviewException(
        error.message,
        statusCode: error.statusCode,
      );
    } catch (_) {
      throw const AiReviewException(
        'No se pudo revisar la denuncia. Puedes continuar con el registro.',
      );
    }
  }
}

class AiReviewException implements Exception {
  const AiReviewException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
