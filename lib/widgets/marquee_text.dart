import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Texto de una línea que, si no entra completo, se desplaza de derecha a izquierda
/// en bucle continuo: el principio del texto vuelve a aparecer después de un espacio.
/// Ciclo: pausa al inicio -> desplazamiento de un ciclo completo -> repite.
class MarqueeText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Duration startPause; // pausa con el texto quieto antes de cada recorrido
  final double gap; // espacio entre el final del texto y su repetición
  final double pixelsPerSecond; // velocidad de desplazamiento
  final double fadeWidth;

  const MarqueeText({
    super.key,
    required this.text,
    this.style,
    this.startPause = const Duration(seconds: 2),
    this.gap = 40,
    this.pixelsPerSecond = 35,
    this.fadeWidth = 18, // ← NUEVO
  });

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> {
  final ScrollController _controller = ScrollController();
  int _runId = 0; // permite cancelar el ciclo anterior
  double _cycleDistance = 0; // ancho del texto + gap; 0 = el texto entra completo

  @override
  void initState() {
    super.initState();
    _startLoop();
  }

  @override
  void didUpdateWidget(covariant MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      if (_controller.hasClients) _controller.jumpTo(0);
      _startLoop();
    }
  }

  @override
  void dispose() {
    _runId++; // cancela el ciclo en curso
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startLoop() async {
    final runId = ++_runId;
    bool cancelled() => !mounted || runId != _runId;

    await Future<void>.delayed(const Duration(milliseconds: 100));

    while (!cancelled()) {
      try {
        if (!_controller.hasClients || _cycleDistance <= 0) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }

        await Future<void>.delayed(widget.startPause);
        if (cancelled()) return;
        if (!_controller.hasClients || _cycleDistance <= 0) continue;

        final distance = _cycleDistance;
        final ms = (distance / widget.pixelsPerSecond * 1000).round();
        await _controller.animateTo(
          distance,
          duration: Duration(milliseconds: ms),
          curve: Curves.linear,
        );
        if (cancelled()) return;

        // La segunda copia del texto queda exactamente donde estaba la primera: el salto no se ve
        if (_controller.hasClients) _controller.jumpTo(0);
      } catch (_) {
        // El layout pudo cambiar durante la animación: reintentamos en la próxima vuelta
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(widget.style);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: effectiveStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();

        final textWidth = painter.width;
        painter.dispose();

        final overflows = textWidth > constraints.maxWidth;
        _cycleDistance = overflows ? textWidth + widget.gap : 0;

        if (!overflows) {
          return Text(widget.text, style: widget.style, maxLines: 1, overflow: TextOverflow.ellipsis);
        }

        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            // Difuminado izquierdo: crece al empezar a correr y se apaga al final del ciclo,
            // para que el reinicio del bucle no se note.
            final offset = _controller.hasClients ? _controller.offset : 0.0;
            final distanceToEnd = _cycleDistance - offset;
            final leftFade = (offset < distanceToEnd ? offset : distanceToEnd) / widget.fadeWidth;
            final leftAlpha = 1.0 - leftFade.clamp(0.0, 1.0);

            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) {
                final f = (widget.fadeWidth / bounds.width).clamp(0.0, 0.5);
                return LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: leftAlpha),
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0.0, f, 1.0 - f, 1.0],
                ).createShader(bounds);
              },
              child: child,
            );
          },
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(
              children: [
                Text(widget.text, style: widget.style, maxLines: 1, softWrap: false),
                SizedBox(width: widget.gap),
                Text(widget.text, style: widget.style, maxLines: 1, softWrap: false),
              ],
            ),
          ),
        );
      },
    );
  }
}
