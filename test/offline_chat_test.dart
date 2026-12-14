import 'dart:convert';
import 'dart:io';

import 'package:chatbot/service/faq_offline.dart';
import 'package:chatbot/view/screens/offline_chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final faq = FaqOffline.fromJson(
      jsonDecode(File(FaqOffline.asset).readAsStringSync()) as Map<String, dynamic>);

  Future<void> abrir(WidgetTester tester, {bool sinInternet = true}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox()); // desmonta una pantalla anterior
    await tester.pumpWidget(MaterialApp(
      home: OfflineChat(sinInternet: sinInternet, cargarFaq: () async => faq),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String texto) async {
    await tester.enterText(find.byType(TextField), texto);
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
  }

  /// Texto visible en las burbujas (MarkdownBody arma RichText).
  bool hayTexto(String fragmento) => find
      .byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().contains(fragmento))
      .evaluate()
      .isNotEmpty;

  testWidgets('saluda según el motivo y muestra los primeros temas', (tester) async {
    await abrir(tester);
    expect(hayTexto('no tienes conexión a internet'), isTrue);
    expect(find.text('Automuestreo'), findsOneWidget);
    expect(find.text('Más temas'), findsOneWidget);

    await abrir(tester, sinInternet: false);
    expect(hayTexto('el asistente no está disponible'), isTrue);
  });

  testWidgets('crisis: responde el texto fijo sin buscar', (tester) async {
    await abrir(tester);
    await escribir(tester, 'me quiero matar');
    expect(hayTexto('911'), isTrue);
    expect(hayTexto('¿Te refieres a alguna'), isFalse);
  });

  testWidgets('una pregunta ofrece sugerencias y al elegir una muestra la respuesta validada',
      (tester) async {
    await abrir(tester);
    await escribir(tester, '¿qué es el vph?');
    expect(hayTexto('¿Te refieres a alguna de estas preguntas?'), isTrue);
    expect(find.text('Ninguna, ver temas'), findsOneWidget);

    final concepto = faq.respuestas.firstWhere((r) => r.id == 'utter_vph_concepto');
    await tester.tap(find.text(concepto.titulo));
    await tester.pumpAndSettle();
    expect(hayTexto('Virus del Papiloma Humano'), isTrue);
    expect(find.text('Ver temas'), findsOneWidget);
  });

  testWidgets('sin coincidencias muestra todos los temas; un tema lista sus preguntas',
      (tester) async {
    await abrir(tester);
    await escribir(tester, 'xyzzy qwerty');
    expect(hayTexto('No encontré esa pregunta'), isTrue);
    expect(find.text('Posparto'), findsOneWidget);

    await tester.tap(find.text('Violencia de género'));
    await tester.pumpAndSettle();
    expect(hayTexto('Estas son las preguntas que puedo responder sobre'), isTrue);
    final violencia = faq.temas.firstWhere((t) => t.id == 'violencia').respuestas;
    expect(violencia.length, greaterThan(16)); // la prueba necesita al menos 3 páginas

    // Página 1: las primeras 8, "Ver más" y "Ver temas".
    expect(find.text(violencia[0].titulo), findsOneWidget);
    expect(find.text(violencia[7].titulo), findsOneWidget);
    expect(find.text(violencia[8].titulo), findsNothing);
    expect(find.text('Ver más'), findsOneWidget);

    // Página 2: de la 9 a la 16.
    await tester.tap(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(find.text(violencia[8].titulo), findsOneWidget);
    expect(find.text(violencia[0].titulo), findsNothing);

    // Última página: sin "Ver más".
    await tester.tap(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(find.text(violencia.last.titulo), findsOneWidget);
    expect(find.text('Ver más'), findsNothing);
    expect(find.text('Ver temas'), findsOneWidget);
  });
}
