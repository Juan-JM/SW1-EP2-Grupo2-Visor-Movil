import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api_client.dart';
import '../theme.dart';
import 'common.dart';

/// Controla el lienzo desde la barra de la app (encuadrar, recargar).
class DiagramCanvasController {
  _DiagramCanvasState? _state;

  void fit() => _state?._fit();
  void reload() => _state?._open();

  /// Solo en modo edición: la web analiza la foto y suma lo que encuentra.
  Future<void> importPhoto(String base64Jpeg) async => _state?._importPhoto(base64Jpeg);
}

/// El lienzo es la web embebida: la vista "Ver" (`?embed=1`) o, con
/// [editable], el editor (`?app=1`). Es el mismo motor, con las mismas
/// relaciones, clases asociativas y tiempo real. La app no dibuja nada.
class DiagramCanvas extends StatefulWidget {
  const DiagramCanvas({
    super.key,
    required this.api,
    required this.diagramId,
    this.editable = false,
    this.controller,
    this.onUpdated,
    this.onImported,
    this.onPickPhoto,
  });

  final ApiClient api;
  final String diagramId;
  final bool editable;
  final DiagramCanvasController? controller;
  final VoidCallback? onUpdated;

  /// Terminó una importación de foto: `{success, classesCreated, error…}`.
  final ValueChanged<Map<String, dynamic>>? onImported;

  /// Tocaron "Importar foto" en el editor.
  final VoidCallback? onPickPhoto;

  @override
  State<DiagramCanvas> createState() => _DiagramCanvasState();
}

class _DiagramCanvasState extends State<DiagramCanvas> {
  late final WebViewController _web;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.background)
      ..addJavaScriptChannel('UmlApp', onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            // Por si la página no avisa "ready" (p. ej. un error del servidor).
            Future.delayed(const Duration(seconds: 4), () {
              if (mounted && _loading) setState(() => _loading = false);
            });
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) {
                setState(() {
                  _loading = false;
                  _error = 'No se pudo abrir el lienzo. Revisa tu conexión.';
                });
              }
            }
          },
        ),
      );

    _open();
  }

  @override
  void didUpdateWidget(DiagramCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Se reutiliza el WebView: al salir del editor, la página guarda lo pendiente.
    if (oldWidget.editable != widget.editable) _open();
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final url = await widget.api.viewerUrl(widget.diagramId, edit: widget.editable);
      await _web.loadRequest(url);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    }
  }

  void _fit() => _web.runJavaScript('window.umlViewerFit && window.umlViewerFit()');

  Future<void> _importPhoto(String base64Jpeg) => _web.runJavaScript(
    "window.umlImportPhoto ? window.umlImportPhoto('$base64Jpeg', 'image/jpeg') : "
    "UmlApp.postMessage(JSON.stringify({type: 'import', success: false, error: 'El editor todavía no está listo.'}))",
  );

  void _onMessage(JavaScriptMessage message) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    switch (data['type']) {
      case 'ready':
        if (mounted) setState(() => _loading = false);
      case 'updated':
        widget.onUpdated?.call();
      case 'pickPhoto':
        widget.onPickPhoto?.call();
      case 'import':
        widget.onImported?.call(data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;

    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _web)),
        if (error != null)
          Positioned.fill(
            child: ColoredBox(
              color: AppColors.background,
              child: Center(
                child: EmptyState(
                  icon: Icons.wifi_off_rounded,
                  title: 'Lienzo no disponible',
                  message: error,
                  action: OutlinedButton(onPressed: _open, child: const Text('Reintentar')),
                ),
              ),
            ),
          ),
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: _loading && error == null ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: const ColoredBox(
              color: AppColors.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4)),
                    SizedBox(height: 14),
                    Text('Abriendo lienzo…', style: TextStyle(color: AppColors.muted)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
