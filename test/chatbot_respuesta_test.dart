import 'package:chatbot/model/responses/chatbot_respuesta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatbotRespuesta', () {
    test('lee la respuesta del backend y arma los botones existentes', () {
      final r = ChatbotRespuesta.fromJson({
        'respuesta': 'Si estás sufriendo violencia, tienes opciones para denunciar.',
        'detalle': '**Denunciar en Azuay**: llama al 911…',
        'recurso': 'violencia.pdf',
        'ruta': 'faq',
        'fuentes': [
          {'tipo': 'faq_validada', 'etiqueta': 'Respuesta validada CLIAS', 'url': null}
        ],
        'interaccionId': '12',
      });

      expect(r.ruta, 'faq');
      expect(r.quickReplies(), [
        {'title': 'Más información', 'payload': '**Denunciar en Azuay**: llama al 911…'},
        {'title': 'Ver imagen', 'payload': 'violencia.pdf'},
      ]);
      // Las FAQ validadas no agregan línea de fuentes.
      expect(r.textoParaMostrar(), r.respuesta);
    });

    test('sin detalle ni recurso no hay botones', () {
      final r = ChatbotRespuesta.fromJson(
          {'respuesta': 'Hola', 'detalle': null, 'recurso': '', 'ruta': 'faq', 'fuentes': []});
      expect(r.detalle, isNull);
      expect(r.recurso, isNull);
      expect(r.quickReplies(), isNull);
    });

    test('las guías oficiales se listan como fuentes bajo la respuesta', () {
      final r = ChatbotRespuesta.fromJson({
        'respuesta': 'Las vacunas se conservan entre +2 °C y +8 °C [1].',
        'ruta': 'rag',
        'fuentes': [
          {'tipo': 'documento', 'etiqueta': 'MSP Ecuador, 2026: Manual de Inmunizaciones, p. 58'},
          {'tipo': 'documento', 'etiqueta': 'MSP Ecuador, 2026: Manual de Inmunizaciones, p. 58'},
          {'tipo': 'faq_validada', 'etiqueta': 'Respuesta validada CLIAS'},
        ],
      });

      expect(
        r.textoParaMostrar(),
        'Las vacunas se conservan entre +2 °C y +8 °C.\n\n'
        '_Fuentes: MSP Ecuador, 2026: Manual de Inmunizaciones, p. 58_',
      );
    });

    test('en respuestas generadas quita las marcas [n] sin dejar espacios sueltos', () {
      final r = ChatbotRespuesta.fromJson({
        'respuesta': 'Si estás en peligro, llama al 911 [1]. También hay apoyo [1][2] y '
            'centros de atención [1, 2]: 07 284 2601 [3].\n\n_Aviso de respuesta generada._',
        'ruta': 'rag',
        'fuentes': [
          {'tipo': 'faq_validada', 'etiqueta': 'Respuesta validada CLIAS'},
        ],
      });

      expect(
        r.textoParaMostrar(),
        'Si estás en peligro, llama al 911. También hay apoyo y '
        'centros de atención: 07 284 2601.\n\n_Aviso de respuesta generada._',
      );
    });

    test('no toca los corchetes de las FAQ validadas ni de las respuestas fijas', () {
      for (final ruta in ['faq', 'fijo']) {
        final r = ChatbotRespuesta.fromJson(
            {'respuesta': 'Texto validado [1].', 'ruta': ruta, 'fuentes': []});
        expect(r.textoParaMostrar(), 'Texto validado [1].');
      }
    });
  });
}
