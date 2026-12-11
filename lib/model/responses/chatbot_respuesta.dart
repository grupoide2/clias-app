/// Respuesta del chatbot RAG, tal como la entrega clias-backend en
/// POST /sesion-chat/chatbot/{sessionId}/mensaje.
class ChatbotRespuesta {
  /// Texto principal (markdown).
  final String respuesta;

  /// Texto del botón "Más información" (teléfonos, instituciones…). Puede ser null.
  final String? detalle;

  /// Nombre del PDF/imagen que se abre con /archivo/nombre/{nombre}. Puede ser null.
  final String? recurso;

  /// faq (respuesta validada) | rag (generada) | fijo (crisis/violencia) | error.
  final String ruta;

  final List<FuenteChatbot> fuentes;

  const ChatbotRespuesta({
    required this.respuesta,
    this.detalle,
    this.recurso,
    required this.ruta,
    this.fuentes = const [],
  });

  factory ChatbotRespuesta.fromJson(Map<String, dynamic> json) {
    String? texto(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return ChatbotRespuesta(
      respuesta: texto(json['respuesta']) ?? '',
      detalle: texto(json['detalle']),
      recurso: texto(json['recurso']),
      ruta: texto(json['ruta']) ?? 'desconocida',
      fuentes: (json['fuentes'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(FuenteChatbot.fromJson)
          .toList(),
    );
  }

  /// Botones bajo la respuesta, en el mismo formato que usaba Rasa
  /// ({title, payload}), para reutilizar los diálogos existentes del chat.
  List<Map<String, dynamic>>? quickReplies() {
    final botones = <Map<String, dynamic>>[
      if (detalle != null) {'title': 'Más información', 'payload': detalle},
      if (recurso != null) {'title': 'Ver imagen', 'payload': recurso},
    ];
    return botones.isEmpty ? null : botones;
  }

  /// Marcas de cita del LLM: [1], [1][2], [1, 2], con el espacio que las precede.
  static final RegExp _citas = RegExp(r'\s*\[\d+(?:\s*[,;]\s*\d+)*\]');

  /// Texto de la burbuja: la respuesta y, si hubo guías oficiales, la lista de fuentes.
  ///
  /// En las respuestas generadas (ruta rag) se quitan las marcas [n]: el backend no envía a qué
  /// número corresponde cada fuente y, cuando citan una FAQ validada, no hay nada que mostrar,
  /// así que quedaban sueltas. Las guías oficiales siguen listadas al final.
  String textoParaMostrar() {
    final texto = ruta == 'rag' ? respuesta.replaceAll(_citas, '') : respuesta;
    final documentos = fuentes
        .where((f) => f.tipo == 'documento' && f.etiqueta != null)
        .map((f) => f.etiqueta!)
        .toSet()
        .toList();
    if (documentos.isEmpty) return texto;
    return '$texto\n\n_Fuentes: ${documentos.join(' · ')}_';
  }
}

class FuenteChatbot {
  final String tipo;
  final String? etiqueta;
  final String? url;

  const FuenteChatbot({required this.tipo, this.etiqueta, this.url});

  factory FuenteChatbot.fromJson(Map<String, dynamic> json) => FuenteChatbot(
        tipo: json['tipo']?.toString() ?? 'desconocido',
        etiqueta: json['etiqueta']?.toString(),
        url: json['url']?.toString(),
      );
}
