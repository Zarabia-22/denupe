import 'package:flutter_test/flutter_test.dart';
import 'package:denupe/services/ai_review_service.dart';

void main() {
  group('AiReviewResult', () {
    test('interpreta observaciones y sugerencia de descripción', () {
      final result = AiReviewResult.fromJson({
        'estado_revision': 'requiere_mejoras',
        'resumen': 'La categoría no coincide con el problema reportado.',
        'calidad_descripcion': 'insuficiente',
        'observaciones': [
          {
            'tipo': 'categoria',
            'campo': 'categoria',
            'mensaje': 'La categoría no corresponde.',
            'recomendacion': 'Selecciona Limpieza y residuos.',
            'severidad': 'alta',
          },
        ],
        'aspectos_correctos': ['Se indicó una ubicación general válida.'],
        'recomendacion_descripcion_imagen':
            'Se observa acumulación de residuos en un área verde.',
        'puede_continuar': true,
      });

      expect(result.status, 'requiere_mejoras');
      expect(result.descriptionQuality, 'insuficiente');
      expect(result.observations, hasLength(1));
      expect(result.observations.first.field, 'categoria');
      expect(result.correctAspects, hasLength(1));
      expect(result.hasDescriptionSuggestion, isTrue);
      expect(result.canContinue, isTrue);
    });

    test('mantiene nula la sugerencia cuando no hay fotografía útil', () {
      final result = AiReviewResult.fromJson({
        'estado_revision': 'correcta',
        'resumen': 'La denuncia contiene información suficiente.',
        'calidad_descripcion': 'buena',
        'observaciones': [],
        'aspectos_correctos': [],
        'recomendacion_descripcion_imagen': null,
        'puede_continuar': true,
      });

      expect(result.hasDescriptionSuggestion, isFalse);
      expect(result.imageDescriptionSuggestion, isNull);
    });
  });
}
