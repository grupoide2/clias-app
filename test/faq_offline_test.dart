import 'dart:convert';
import 'dart:io';

import 'package:chatbot/service/faq_offline.dart';
import 'package:flutter_test/flutter_test.dart';

/// El paquete y los resultados esperados los genera scripts/exportar_offline.py (clias-rag):
///   exportar_offline.py exportar && exportar_offline.py evaluar --fixture test/fixtures/faq_offline_esperado.json
/// Si se regenera uno, hay que regenerar el otro.
void main() {
  late FaqOffline faq;

  setUpAll(() {
    faq = FaqOffline.fromJson(
        jsonDecode(File(FaqOffline.asset).readAsStringSync()) as Map<String, dynamic>);
  });

  group('normalización (igual que unaccent/NFD)', () {
    test('minúsculas, sin tildes y ñ → n', () {
      expect(sinTildes('¿Qué es el VPH? Año, PEQUEÑA, pingüino'),
          '¿que es el vph? ano, pequena, pinguino');
      expect(normalizar('¿Qué es el VPH?  ¡Dímelo!'), 'que es el vph dimelo');
    });
  });

  group('paquete', () {
    test('trae respuestas, temas del menú y respuestas fijas', () {
      expect(faq.respuestas, hasLength(165));
      expect(faq.temas.map((t) => t.id).take(4),
          ['automuestreo', 'vph', 'cancer', 'violencia']);
      expect(faq.temas.every((t) => t.respuestas.isNotEmpty), isTrue);
      expect(faq.fijas.map((f) => f.clave), containsAll(['crisis_suicidio', 'violencia_en_curso']));
    });
  });

  group('respuestas fijas sin conexión', () {
    test('crisis y violencia se detectan antes de buscar', () {
      expect(faq.respuestaFija('me quiero matar ):')?.clave, 'crisis_suicidio');
      expect(faq.respuestaFija('Ya no quiero VIVIR')?.clave, 'crisis_suicidio');
      expect(faq.respuestaFija('mi pareja me está golpeando')?.clave, 'violencia_en_curso');
      expect(faq.respuestaFija('me quiere matar mi esposo')?.clave, 'violencia_en_curso');
    });

    test('las preguntas normales no las activan', () {
      for (final m in [
        '¿el VPH mata?',
        '¿el cáncer me puede matar?',
        '¿me puedo lastimar al hacer el automuestreo?',
        'me matan los nervios por el resultado',
      ]) {
        expect(faq.respuestaFija(m), isNull, reason: m);
      }
    });
  });

  group('búsqueda', () {
    test('ofrece la respuesta esperada para preguntas claras', () {
      expect(faq.sugerencias('¿qué es el vph?').map((r) => r.id), contains('utter_vph_concepto'));
      expect(faq.sugerencias('xyzzy qwerty'), isEmpty);
    });

    test('mismos resultados que la búsqueda de referencia en Python', () {
      final esperado = jsonDecode(
              File('test/fixtures/faq_offline_esperado.json').readAsStringSync()) as List;
      var iguales = 0;
      final distintos = <String>[];
      for (final caso in esperado.cast<Map<String, dynamic>>()) {
        final consulta = caso['consulta'] as String;
        expect(faq.respuestaFija(consulta)?.clave, caso['fija'], reason: consulta);
        final obtenidas = faq.sugerencias(consulta).map((r) => r.id).toList();
        if (listEquals(obtenidas, (caso['sugerencias'] as List).cast<String>())) {
          iguales++;
        } else {
          distintos.add('$consulta\n  Dart:   $obtenidas\n  Python: ${caso['sugerencias']}');
        }
      }
      // Paridad exacta (588/588 el 14 dic). Si algún día falla por un empate de punto flotante
      // (sumas en otro orden), revisar el caso antes de relajar la condición.
      expect(iguales, esperado.length,
          reason: 'Coinciden $iguales de ${esperado.length}:\n${distintos.take(10).join('\n')}');
    });
  });
}

bool listEquals(List<String> a, List<String> b) =>
    a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);
