import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// FAQ validadas para el modo sin conexión (assets/faq_offline.json).
///
/// El paquete lo genera `scripts/exportar_offline.py` de clias-rag desde la misma base que usa
/// el chat en línea. La búsqueda replica la de referencia de ese script; la prueba
/// test/faq_offline_test.dart compara los resultados con test/fixtures/faq_offline_esperado.json.
///
/// Sin conexión no hay embeddings: la búsqueda por palabras acierta la primera opción en ~72 %
/// de los casos, así que nunca se responde directo. Se ofrecen sugerencias y la usuaria elige.
class FaqOffline {
  static const String asset = 'assets/faq_offline.json';

  final List<RespuestaOffline> respuestas;
  final List<TemaOffline> temas;
  final List<FijaOffline> fijas;
  final String generadoEn;
  final int numeroSugerencias;
  final BuscadorOffline _buscador;

  FaqOffline._(this.respuestas, this.temas, this.fijas, this.generadoEn,
      this.numeroSugerencias, this._buscador);

  static Future<FaqOffline> cargar([AssetBundle? bundle]) async {
    final texto = await (bundle ?? rootBundle).loadString(asset);
    return FaqOffline.fromJson(jsonDecode(texto) as Map<String, dynamic>);
  }

  factory FaqOffline.fromJson(Map<String, dynamic> json) {
    final respuestas = (json['respuestas'] as List)
        .map((r) => RespuestaOffline.fromJson(r as Map<String, dynamic>))
        .toList();
    final temas = (json['temas'] as List)
        .map((t) => TemaOffline(
              id: t['id'] as String,
              titulo: t['titulo'] as String,
              respuestas: (t['respuestas'] as List)
                  .map((i) => respuestas[i as int])
                  .toList(),
            ))
        .toList();
    final fijas = (json['fijas'] as List)
        .map((f) => FijaOffline.fromJson(f as Map<String, dynamic>))
        .toList();
    final preguntas = json['preguntas'] as List;
    final cfg = json['busqueda'] as Map<String, dynamic>;
    final buscador = BuscadorOffline(
      preguntas: preguntas.map((p) => (p as List)[0] as String).toList(),
      respuestaDe:
          preguntas.map((p) => respuestas[(p as List)[1] as int]).toList(),
      stopwords: (json['stopwords'] as List).cast<String>().toSet(),
      k1: (cfg['k1'] as num).toDouble(),
      b: (cfg['b'] as num).toDouble(),
      topPorRespuesta: cfg['top_por_respuesta'] as int,
      minLargoPlural: cfg['min_largo_plural'] as int,
    );
    return FaqOffline._(respuestas, temas, fijas,
        json['generado_en'] as String? ?? '', cfg['sugerencias'] as int, buscador);
  }

  /// Respuesta fija (crisis, violencia) si el mensaje coincide con alguno de sus patrones.
  /// Se revisa antes de buscar, igual que en el chat en línea.
  FijaOffline? respuestaFija(String mensaje) {
    final texto = sinTildes(mensaje);
    for (final f in fijas) {
      if (f.patrones.any((p) => p.hasMatch(texto))) return f;
    }
    return null;
  }

  /// Las mejores respuestas para ofrecer como botones. Vacía si ninguna palabra coincide.
  List<RespuestaOffline> sugerencias(String mensaje, {int? cuantas}) => _buscador
      .buscar(mensaje)
      .take(cuantas ?? numeroSugerencias)
      .map((r) => r.respuesta)
      .toList();
}

class RespuestaOffline {
  final String id;
  final String? tema;
  final String titulo;
  final String respuesta;
  final String? detalle;

  const RespuestaOffline({
    required this.id,
    required this.tema,
    required this.titulo,
    required this.respuesta,
    this.detalle,
  });

  factory RespuestaOffline.fromJson(Map<String, dynamic> json) => RespuestaOffline(
        id: json['id'] as String,
        tema: json['tema'] as String?,
        titulo: json['titulo'] as String,
        respuesta: json['respuesta'] as String,
        detalle: (json['detalle'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['detalle'] as String,
      );
}

class TemaOffline {
  final String id;
  final String titulo;
  final List<RespuestaOffline> respuestas;

  const TemaOffline({required this.id, required this.titulo, required this.respuestas});
}

class FijaOffline {
  final String clave;
  final List<RegExp> patrones;
  final String respuesta;
  final String? detalle;

  const FijaOffline({
    required this.clave,
    required this.patrones,
    required this.respuesta,
    this.detalle,
  });

  factory FijaOffline.fromJson(Map<String, dynamic> json) => FijaOffline(
        clave: json['clave'] as String,
        patrones: (json['patrones'] as List).map((p) => RegExp(p as String)).toList(),
        respuesta: json['respuesta'] as String,
        detalle: (json['detalle'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['detalle'] as String,
      );
}

class ResultadoOffline {
  final RespuestaOffline respuesta;
  final double puntaje;

  const ResultadoOffline(this.respuesta, this.puntaje);
}

// ----------------------------------------------------------------------------- normalización
// Debe dar lo mismo que el script de referencia (Python: minúsculas + NFD sin marcas
// diacríticas, como unaccent en Postgres). Dart no trae NFD: se mapean los caracteres latinos.

const Map<String, String> _sinMarca = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ñ': 'n', 'ç': 'c', 'ý': 'y', 'ÿ': 'y',
};

/// Minúsculas y sin tildes (ñ → n). Conserva la puntuación: así se comparan los patrones fijos.
String sinTildes(String texto) {
  final buf = StringBuffer();
  for (final c in texto.toLowerCase().split('')) {
    buf.write(_sinMarca[c] ?? c);
  }
  return buf.toString();
}

final RegExp _noAlfanumerico = RegExp(r'[^a-z0-9]+');

/// Solo [a-z0-9] separados por un espacio.
String normalizar(String texto) =>
    sinTildes(texto).replaceAll(_noAlfanumerico, ' ').trim();

// ----------------------------------------------------------------------------- búsqueda

/// BM25 sobre las preguntas de ejemplo; puntaje de una respuesta = media de sus N mejores.
class BuscadorOffline {
  final Set<String> stopwords;
  final double k1;
  final double b;
  final int topPorRespuesta;
  final int minLargoPlural;
  final List<RespuestaOffline> respuestaDe;

  late final List<Map<String, int>> _tf;
  late final List<int> _largo;
  late final double _promedio;
  final Map<String, int> _df = {};
  final Map<String, List<int>> _post = {};

  BuscadorOffline({
    required List<String> preguntas,
    required this.respuestaDe,
    required this.stopwords,
    this.k1 = 1.2,
    this.b = 0.75,
    this.topPorRespuesta = 3,
    this.minLargoPlural = 5,
  }) {
    _tf = preguntas.map((p) {
      final c = <String, int>{};
      for (final t in tokens(p)) {
        c[t] = (c[t] ?? 0) + 1;
      }
      return c;
    }).toList();
    _largo = _tf.map((c) => c.values.fold(0, (a, b) => a + b)).toList();
    _promedio = _largo.isEmpty ? 1 : _largo.reduce((a, b) => a + b) / _largo.length;
    for (var i = 0; i < _tf.length; i++) {
      for (final t in _tf[i].keys) {
        _df[t] = (_df[t] ?? 0) + 1;
        (_post[t] ??= []).add(i);
      }
    }
  }

  List<String> tokens(String texto) {
    final salida = <String>[];
    for (var w in normalizar(texto).split(' ')) {
      if (w.isEmpty || stopwords.contains(w)) continue;
      if (w.length >= minLargoPlural) {
        if (w.endsWith('es')) {
          w = w.substring(0, w.length - 2);
        } else if (w.endsWith('s')) {
          w = w.substring(0, w.length - 1);
        }
      }
      salida.add(w);
    }
    return salida;
  }

  double _idf(String t) {
    final df = _df[t]!;
    return math.log(1 + (_tf.length - df + 0.5) / (df + 0.5));
  }

  List<ResultadoOffline> buscar(String consulta) {
    final porPregunta = <int, double>{};
    for (final t in tokens(consulta).toSet()) {
      if (!_df.containsKey(t)) continue;
      final idf = _idf(t);
      for (final i in _post[t]!) {
        final tf = _tf[i][t]!;
        porPregunta[i] = (porPregunta[i] ?? 0) +
            idf * tf * (k1 + 1) / (tf + k1 * (1 - b + b * _largo[i] / _promedio));
      }
    }
    final porRespuesta = <RespuestaOffline, List<double>>{};
    porPregunta.forEach((i, v) => (porRespuesta[respuestaDe[i]] ??= []).add(v));
    final resultados = porRespuesta.entries.map((e) {
      final vs = e.value..sort((a, b) => b.compareTo(a));
      final suma = vs.take(topPorRespuesta).fold(0.0, (a, b) => a + b);
      return ResultadoOffline(e.key, suma / topPorRespuesta);
    }).toList()
      ..sort((a, b) {
        final c = b.puntaje.compareTo(a.puntaje);
        return c != 0 ? c : a.respuesta.id.compareTo(b.respuesta.id);
      });
    return resultados;
  }
}
