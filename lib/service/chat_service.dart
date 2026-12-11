import 'dart:async';
import 'dart:convert';

import 'package:chatbot/model/responses/chatbot_respuesta.dart';
import 'package:chatbot/service/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

final _log = Logger('ChatService');

/// Error del chatbot con un mensaje seguro para mostrar a la usuaria.
class ChatbotException implements Exception {
  final String mensaje;

  /// true si el asistente no respondió (sin red, timeout, 5xx o respuesta inválida):
  /// la pantalla ofrece entonces las respuestas sin conexión. false para errores de la
  /// petición (sesión expirada, mensaje inválido), que no se arreglan yendo al modo offline.
  final bool servicioCaido;

  const ChatbotException(this.mensaje, {this.servicioCaido = false});

  @override
  String toString() => mensaje;
}

/// Chat con el asistente RAG a través de clias-backend
/// (POST /sesion-chat/chatbot/{sessionId}/mensaje, con el JWT de la usuaria).
///
/// El sessionId es el de la sesión creada con /sesion-chat/chatbot/inicio: un UUID
/// por conversación. Nunca se envía el publicId de la cuenta.
class ChatService {
  static const Duration tiempoMaximo = Duration(seconds: 120);

  static const String mensajeNoDisponible =
      'El asistente no está disponible en este momento. Por favor, inténtalo de nuevo '
      'en unos minutos. Si es una emergencia, llama al 911.';
  static const String mensajeSesionExpirada =
      'Tu sesión expiró. Vuelve a ingresar a la aplicación para seguir conversando.';
  static const String mensajeSinConexion =
      'No pudimos conectarnos. Revisa tu conexión a internet e inténtalo de nuevo. '
      'Si es una emergencia, llama al 911.';

  final http.Client _client;
  final Future<Map<String, String>> Function() _headers;

  /// [client] y [headers] se pueden reemplazar en las pruebas.
  ChatService({http.Client? client, Future<Map<String, String>> Function()? headers})
      : _client = client ?? http.Client(),
        _headers = headers ?? ApiClient.authHeaders;

  /// Envía el mensaje y devuelve la respuesta del asistente.
  /// Lanza [ChatbotException] con un texto apto para mostrar si algo falla.
  Future<ChatbotRespuesta> enviarMensaje({
    required String sessionId,
    required String mensaje,
    Duration? limite,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            ApiClient.uri('/sesion-chat/chatbot/$sessionId/mensaje'),
            headers: await _headers(),
            body: jsonEncode({'mensaje': mensaje}),
          )
          .timeout(limite ?? tiempoMaximo);
    } on TimeoutException {
      _log.warning('Chatbot: tiempo de espera agotado');
      throw const ChatbotException(mensajeNoDisponible, servicioCaido: true);
    } on http.ClientException catch (e) {
      _log.warning('Chatbot: sin conexión con el servidor: $e');
      throw const ChatbotException(mensajeSinConexion, servicioCaido: true);
    } catch (e) {
      _log.severe('Chatbot: error inesperado al enviar: $e');
      throw const ChatbotException(mensajeNoDisponible, servicioCaido: true);
    }

    // El backend responde JSON en UTF-8; se decodifica explícitamente para no romper las tildes.
    final cuerpo = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode == 200) {
      try {
        final respuesta = ChatbotRespuesta.fromJson(jsonDecode(cuerpo) as Map<String, dynamic>);
        if (respuesta.respuesta.isEmpty) throw const FormatException('respuesta vacía');
        return respuesta;
      } catch (e) {
        _log.severe('Chatbot: respuesta inválida: $e');
        throw const ChatbotException(mensajeNoDisponible, servicioCaido: true);
      }
    }

    _log.warning('Chatbot: HTTP ${response.statusCode}');
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ChatbotException(mensajeSesionExpirada);
    }
    throw ChatbotException(
      ApiClient.errorMessage(cuerpo) ?? mensajeNoDisponible,
      servicioCaido: response.statusCode >= 500,
    );
  }

  void cerrar() => _client.close();
}
