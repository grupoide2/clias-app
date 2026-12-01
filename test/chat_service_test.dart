import 'dart:convert';

import 'package:chatbot/service/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _sessionId = '6043554f-06c7-407d-8c4b-ddfde6494edf';

Future<Map<String, String>> _headers() async =>
    {'Authorization': 'Bearer token-de-prueba', 'Content-Type': 'application/json'};

http.Response _json(Object body, int status) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  group('ChatService.enviarMensaje', () {
    test('llama al endpoint del backend con el JWT y la sesión, y lee la respuesta (con tildes)', () async {
      late http.Request recibida;
      final servicio = ChatService(
        headers: _headers,
        client: MockClient((request) async {
          recibida = request;
          return _json({
            'respuesta': 'No, el automuestreo normalmente no duele. Es rápido y cómodo.',
            'detalle': null,
            'recurso': null,
            'ruta': 'faq',
            'fuentes': [],
          }, 200);
        }),
      );

      final r = await servicio.enviarMensaje(sessionId: _sessionId, mensaje: '¿Duele el automuestreo?');

      expect(recibida.method, 'POST');
      expect(recibida.url.path, '/sesion-chat/chatbot/$_sessionId/mensaje');
      expect(recibida.headers['Authorization'], 'Bearer token-de-prueba');
      expect(jsonDecode(recibida.body), {'mensaje': '¿Duele el automuestreo?'});
      expect(r.ruta, 'faq');
      expect(r.respuesta, 'No, el automuestreo normalmente no duele. Es rápido y cómodo.');
    });

    test('503 del backend muestra su mensaje seguro', () async {
      final servicio = ChatService(
        headers: _headers,
        client: MockClient((_) async => _json(
            {'tipo': 'SERVICE_UNAVAILABLE', 'mensaje': 'El asistente no está disponible en este momento.'},
            503)),
      );

      expect(
        () => servicio.enviarMensaje(sessionId: _sessionId, mensaje: 'hola'),
        throwsA(isA<ChatbotException>()
            .having((e) => e.mensaje, 'mensaje', 'El asistente no está disponible en este momento.')),
      );
    });

    test('401 o 403 pide volver a ingresar', () async {
      for (final status in [401, 403]) {
        final servicio = ChatService(
          headers: _headers,
          client: MockClient((_) async => http.Response('', status)),
        );
        expect(
          () => servicio.enviarMensaje(sessionId: _sessionId, mensaje: 'hola'),
          throwsA(isA<ChatbotException>()
              .having((e) => e.mensaje, 'mensaje', ChatService.mensajeSesionExpirada)),
        );
      }
    });

    test('si el backend no responde a tiempo, mensaje de no disponible', () async {
      final servicio = ChatService(
        headers: _headers,
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return _json({'respuesta': 'tarde', 'ruta': 'faq'}, 200);
        }),
      );

      expect(
        () => servicio.enviarMensaje(
            sessionId: _sessionId, mensaje: 'hola', limite: const Duration(milliseconds: 50)),
        throwsA(isA<ChatbotException>()
            .having((e) => e.mensaje, 'mensaje', ChatService.mensajeNoDisponible)),
      );
    });

    test('sin conexión con el servidor, mensaje de revisar la conexión', () async {
      final servicio = ChatService(
        headers: _headers,
        client: MockClient((_) async => throw http.ClientException('Connection refused')),
      );

      expect(
        () => servicio.enviarMensaje(sessionId: _sessionId, mensaje: 'hola'),
        throwsA(isA<ChatbotException>()
            .having((e) => e.mensaje, 'mensaje', ChatService.mensajeSinConexion)),
      );
    });

    test('respuesta vacía o inválida, mensaje de no disponible', () async {
      final servicio = ChatService(
        headers: _headers,
        client: MockClient((_) async => _json({'ruta': 'faq'}, 200)),
      );

      expect(
        () => servicio.enviarMensaje(sessionId: _sessionId, mensaje: 'hola'),
        throwsA(isA<ChatbotException>()
            .having((e) => e.mensaje, 'mensaje', ChatService.mensajeNoDisponible)),
      );
    });
  });
}
