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

    group('servicioCaido (ofrecer respuestas sin conexión)', () {
      Future<ChatbotException> error(MockClient client, {Duration? limite}) async {
        try {
          await ChatService(headers: _headers, client: client)
              .enviarMensaje(sessionId: _sessionId, mensaje: 'hola', limite: limite);
        } on ChatbotException catch (e) {
          return e;
        }
        fail('se esperaba ChatbotException');
      }

      test('true si el asistente no responde: 5xx, sin red, timeout o respuesta inválida', () async {
        expect((await error(MockClient((_) async => _json({'mensaje': 'caído'}, 503)))).servicioCaido, isTrue);
        expect((await error(MockClient((_) async => _json({}, 500)))).servicioCaido, isTrue);
        expect((await error(MockClient((_) async => throw http.ClientException('refused')))).servicioCaido,
            isTrue);
        expect((await error(MockClient((_) async => _json({'ruta': 'faq'}, 200)))).servicioCaido, isTrue);
        final lento = MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return _json({'respuesta': 'tarde', 'ruta': 'faq'}, 200);
        });
        expect((await error(lento, limite: const Duration(milliseconds: 50))).servicioCaido, isTrue);
      });

      test('false en errores de la petición: sesión expirada o mensaje inválido', () async {
        expect((await error(MockClient((_) async => http.Response('', 401)))).servicioCaido, isFalse);
        expect((await error(MockClient((_) async => http.Response('', 403)))).servicioCaido, isFalse);
        expect(
            (await error(MockClient((_) async =>
                    _json({'mensaje': 'El mensaje no puede superar 1000 caracteres'}, 400))))
                .servicioCaido,
            isFalse);
        expect((await error(MockClient((_) async => _json({}, 404)))).servicioCaido, isFalse);
      });
    });
  });
}
