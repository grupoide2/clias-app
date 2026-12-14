import 'package:chatbot/model/requests/message_request.dart';
import 'package:chatbot/service/faq_offline.dart';
import 'package:chatbot/view/widgets/utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

/// Chat sin conexión con las FAQ validadas (assets/faq_offline.json).
///
/// La usuaria puede escribir o navegar por temas. Sin conexión no hay embeddings y la búsqueda
/// por palabras no es lo bastante precisa para responder directo, así que se ofrecen las mejores
/// preguntas como botones y ella elige. 
class OfflineChat extends StatefulWidget {
  /// true: la usuaria no tiene internet. false: hay internet, pero el asistente no responde.
  final bool sinInternet;

  /// Para las pruebas; en la app se carga desde los assets.
  final Future<FaqOffline> Function()? cargarFaq;

  const OfflineChat({super.key, this.sinInternet = true, this.cargarFaq});

  @override
  State<OfflineChat> createState() => _OfflineChatState();
}

enum _Accion { respuesta, tema, verMas, temas, detalle }

class _Boton {
  final String titulo;
  final _Accion accion;
  final RespuestaOffline? respuesta;
  final TemaOffline? tema;
  final String? detalle;

  /// Para "Ver más": desde qué pregunta del tema seguir.
  final int desde;

  const _Boton(this.titulo, this.accion,
      {this.respuesta, this.tema, this.detalle, this.desde = 0});
}

class _OfflineChatState extends State<OfflineChat> {
  static const int _temasIniciales = 4;

  /// Preguntas de un tema por página: con más, los botones tapan el mensaje del bot.
  static const int _preguntasPorPagina = 8;

  final TextEditingController _controller = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  List<_Boton>? _botones;
  FaqOffline? _faq;
  bool _errorCarga = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final faq = await (widget.cargarFaq ?? FaqOffline.cargar)();
      if (!mounted) return;
      setState(() {
        _faq = faq;
        _bot(_bienvenida);
        _botones = _botonesTemas(todos: false);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorCarga = true;
        _bot('No pude abrir las respuestas sin conexión. Si es una emergencia, **llama al 911**.');
      });
    }
  }

  String get _bienvenida {
    final motivo = widget.sinInternet
        ? 'En este momento **no tienes conexión a internet**.'
        : 'En este momento **el asistente no está disponible**.';
    return '👋 ¡Hola! Soy tu asistente virtual de salud.\n$motivo Aun así, puedo responderte '
        'con información validada por profesionales de salud.\n'
        '**Escribe tu pregunta** o **elige un tema**.';
  }

  void _bot(String texto) => _messages.add({"text": texto, "isBot": true});
  void _usuaria(String texto) => _messages.add({"text": texto, "isBot": false});

  List<_Boton> _botonesTemas({required bool todos}) {
    final temas = _faq!.temas;
    final mostrar = todos ? temas : temas.take(_temasIniciales);
    return [
      ...mostrar.map((t) => _Boton(t.titulo, _Accion.tema, tema: t)),
      if (!todos && temas.length > _temasIniciales) const _Boton('Más temas', _Accion.temas),
    ];
  }

  /// Hasta [_preguntasPorPagina] preguntas del tema desde [desde], "Ver más" si quedan y "Ver temas".
  List<_Boton> _paginaDeTema(TemaOffline tema, int desde) {
    final hasta = desde + _preguntasPorPagina;
    return [
      ...tema.respuestas
          .skip(desde)
          .take(_preguntasPorPagina)
          .map((r) => _Boton(r.titulo, _Accion.respuesta, respuesta: r)),
      if (tema.respuestas.length > hasta)
        _Boton('Ver más', _Accion.verMas, tema: tema, desde: hasta),
      const _Boton('Ver temas', _Accion.temas),
    ];
  }

  List<_Boton> _botonesTrasRespuesta(String? detalle) => [
        if (detalle != null) _Boton('Más información', _Accion.detalle, detalle: detalle),
        const _Boton('Ver temas', _Accion.temas),
      ];

  void _enviarTexto() {
    final faq = _faq;
    final mensaje = _controller.text.trim();
    if (faq == null || mensaje.isEmpty) return;
    _controller.clear();
    FocusScope.of(context).unfocus();

    setState(() {
      _usuaria(mensaje);

      final fija = faq.respuestaFija(mensaje);
      if (fija != null) {
        _bot(fija.respuesta);
        _botones = _botonesTrasRespuesta(fija.detalle);
        return;
      }

      final sugerencias = faq.sugerencias(mensaje);
      if (sugerencias.isEmpty) {
        _bot('No encontré esa pregunta entre las respuestas disponibles sin conexión. '
            'Prueba con otras palabras o elige un tema:');
        _botones = _botonesTemas(todos: true);
      } else {
        _bot('Sin conexión solo puedo darte respuestas ya preparadas. '
            '**¿Te refieres a alguna de estas preguntas?**');
        _botones = [
          ...sugerencias.map((r) => _Boton(r.titulo, _Accion.respuesta, respuesta: r)),
          const _Boton('Ninguna, ver temas', _Accion.temas),
        ];
      }
    });
  }

  void _tocar(_Boton boton) {
    switch (boton.accion) {
      case _Accion.detalle:
        _mostrarDialogo(context, boton.detalle!);
      case _Accion.respuesta:
        setState(() {
          _usuaria(boton.titulo);
          _bot(boton.respuesta!.respuesta);
          _botones = _botonesTrasRespuesta(boton.respuesta!.detalle);
        });
      case _Accion.tema:
        setState(() {
          _usuaria(boton.titulo);
          _bot('Estas son las preguntas que puedo responder sobre **${boton.tema!.titulo}**:');
          _botones = _paginaDeTema(boton.tema!, 0);
        });
      case _Accion.verMas:
        setState(() {
          _bot('Más preguntas sobre **${boton.tema!.titulo}**:');
          _botones = _paginaDeTema(boton.tema!, boton.desde);
        });
      case _Accion.temas:
        setState(() {
          _bot('Elige un tema:');
          _botones = _botonesTemas(todos: true);
        });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) {
          return;
        }

        final bool shouldPop = await modalYesNoDialog(
              context: context,
              title: "¿Salir del chat?",
              message: "Se perderá todo el contenido del chat.",
              onYes: () {},
            ) ??
            false;

        if (context.mounted && shouldPop) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: _buildAppBar(),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                  child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(10),
                itemCount: _messages.length + (_botones != null ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_botones != null) {
                    index = index - 1;
                  }

                  if (index < 0) {
                    return _replyButtons(_botones!);
                  }

                  final message = _messages[_messages.length - 1 - index];
                  return _buildChatBubble(MessageRequest(
                      text: message["text"],
                      sender: message["isBot"] ? Sender.bot : Sender.user,
                      loading: false));
                },
              )),
              _buildMessageInput(),
            ],
          ),
        ),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
        iconTheme: IconThemeData(color: AllowedColors.gray),
        elevation: 10,
        title: Row(
          children: [
            Image.asset('assets/images/chatbot.png', height: 30), // Ícono del chatbot
            const SizedBox(width: 10),
            Text(
              "SISA CHAT · sin conexión",
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.bold, color: AllowedColors.red),
            ),
          ],
        ),
        centerTitle: false);
  }

  Widget _buildChatBubble(MessageRequest message) {
    bool isBot = message.sender == Sender.bot;
    return Align(
      alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isBot ? AllowedColors.white : AllowedColors.blue,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: isBot ? const Radius.circular(0) : const Radius.circular(12),
            bottomRight: isBot ? const Radius.circular(12) : const Radius.circular(0),
          ),
        ),
        child: MarkdownBody(
          data: message.text.replaceAll("\n", "  \n"),
          styleSheet: MarkdownStyleSheet(
            p: TextStyle(color: isBot ? AllowedColors.black : AllowedColors.white),
          ),
        ),
      ),
    );
  }

  Widget _replyButtons(List<_Boton> botones) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: botones
          .map((boton) => ElevatedButton(
                onPressed: () => _tocar(boton),
                child: Text(
                  boton.titulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15),
                ),
              ))
          .toList(),
    );
  }

  Widget _buildMessageInput() {
    final habilitado = _faq != null && !_errorCarga;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: habilitado,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _enviarTexto(),
              decoration: InputDecoration(
                hintText: "Escribe tu pregunta...",
                hintStyle: TextStyle(color: AllowedColors.gray, fontSize: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AllowedColors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 10),
          CircleAvatar(
            backgroundColor: habilitado ? AllowedColors.blue : AllowedColors.gray,
            radius: 25,
            child: IconButton(
              icon: const Icon(Icons.send, color: AllowedColors.white),
              onPressed: habilitado ? _enviarTexto : null,
            ),
          ),
        ],
      ),
    );
  }

  void _mostrarDialogo(BuildContext context, String text) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: AllowedColors.white,
          insetPadding: EdgeInsets.zero,
          child: Container(
            width: MediaQuery.of(context).size.width,
            height: MediaQuery.of(context).size.height * 0.9,
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Más información",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    child: MarkdownBody(
                      data: text.replaceAll("\n", "  \n"),
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(color: AllowedColors.black),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.bottomRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text("Cerrar", style: TextStyle(color: AllowedColors.blue)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
