import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';

/// Programmatic controller for [HandwritingCanvas] supporting undo & clear.
class HandwritingCanvasController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];
  int _revision = 0;

  /// Monotonically increasing revision so [CustomPainter.shouldRepaint] reacts
  /// reliably to in-place point additions during live touch drags.
  int get revision => _revision;

  List<List<Offset>> get strokes => List.unmodifiable(
    _strokes.map((stroke) => List<Offset>.unmodifiable(stroke)),
  );

  int get strokeCount => _strokes.length;

  bool get hasStrokes => _strokes.isNotEmpty;

  void startStroke(Offset point) {
    _strokes.add([point]);
    _revision++;
    notifyListeners();
  }

  void appendPoint(Offset point) {
    if (_strokes.isEmpty) {
      startStroke(point);
      return;
    }
    final current = _strokes.last;
    if (current.isNotEmpty && (current.last - point).distanceSquared < 1.0) {
      return;
    }
    current.add(point);
    _revision++;
    notifyListeners();
  }

  /// Removes the most recently drawn stroke, if any.
  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    _revision++;
    notifyListeners();
  }

  /// Clears all strokes from the canvas.
  void clear() {
    if (_strokes.isEmpty) return;
    _strokes.clear();
    _revision++;
    notifyListeners();
  }
}

/// Reusable smooth-touch Chinese handwriting canvas with Mǐzìgé (米字格) grid
/// and optional character guide watermark (`ISS-12`, reusable by `ISS-17`).
class HandwritingCanvas extends StatefulWidget {
  const HandwritingCanvas({
    super.key,
    this.controller,
    this.guideCharacter,
    this.showGuide = true,
    this.strokeWidth = 8.0,
    this.strokeColor,
    this.backgroundColor,
    this.onStrokeCountChanged,
  });

  final HandwritingCanvasController? controller;
  final String? guideCharacter;
  final bool showGuide;
  final double strokeWidth;
  final Color? strokeColor;
  final Color? backgroundColor;
  final ValueChanged<int>? onStrokeCountChanged;

  @override
  State<HandwritingCanvas> createState() => _HandwritingCanvasState();
}

class _HandwritingCanvasState extends State<HandwritingCanvas> {
  HandwritingCanvasController? _internalController;
  int _lastNotifiedStrokeCount = 0;
  int? _activePointerId;

  HandwritingCanvasController get _effectiveController =>
      widget.controller ??
      (_internalController ??= HandwritingCanvasController());

  @override
  void initState() {
    super.initState();
    _lastNotifiedStrokeCount = _effectiveController.strokeCount;
    _effectiveController.addListener(_handleControllerUpdate);
  }

  @override
  void didUpdateWidget(covariant HandwritingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final oldCtrl = oldWidget.controller ?? _internalController;
      oldCtrl?.removeListener(_handleControllerUpdate);
      if (widget.controller != null) {
        _internalController?.dispose();
        _internalController = null;
      }
      _lastNotifiedStrokeCount = _effectiveController.strokeCount;
      _effectiveController.addListener(_handleControllerUpdate);
    }
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_handleControllerUpdate);
    _internalController?.dispose();
    super.dispose();
  }

  void _handleControllerUpdate() {
    final count = _effectiveController.strokeCount;
    if (count != _lastNotifiedStrokeCount) {
      _lastNotifiedStrokeCount = count;
      widget.onStrokeCountChanged?.call(count);
    }
  }

  Offset _clampToSize(Offset raw, Size size) {
    return Offset(
      raw.dx.clamp(0.0, size.width),
      raw.dy.clamp(0.0, size.height),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = widget.backgroundColor ?? colorScheme.surface;
    final inkColor = widget.strokeColor ?? colorScheme.onSurface;
    final gridColor = colorScheme.outlineVariant;
    final guideColor = colorScheme.onSurface.withValues(alpha: 0.16);

    return Semantics(
      label: widget.guideCharacter != null && widget.guideCharacter!.isNotEmpty
          ? 'Khung luyện viết chữ ${widget.guideCharacter}'
          : 'Khung luyện viết chữ Hán',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 280,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 280,
          );

          return ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: colorScheme.outline, width: 1.5),
              ),
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: <Type, GestureRecognizerFactory>{
                  EagerGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        EagerGestureRecognizer
                      >(EagerGestureRecognizer.new, (_) {}),
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (_activePointerId != null) return;
                    _activePointerId = event.pointer;
                    _effectiveController.startStroke(
                      _clampToSize(event.localPosition, size),
                    );
                  },
                  onPointerMove: (event) {
                    if (_activePointerId != event.pointer) return;
                    _effectiveController.appendPoint(
                      _clampToSize(event.localPosition, size),
                    );
                  },
                  onPointerUp: (event) {
                    if (_activePointerId == event.pointer) {
                      _activePointerId = null;
                    }
                  },
                  onPointerCancel: (event) {
                    if (_activePointerId == event.pointer) {
                      _activePointerId = null;
                    }
                  },
                  child: RepaintBoundary(
                    child: ListenableBuilder(
                      listenable: _effectiveController,
                      builder: (context, _) {
                        return CustomPaint(
                          size: size,
                          painter: _HandwritingPainter(
                            strokes: _effectiveController.strokes,
                            revision: _effectiveController.revision,
                            guideCharacter: widget.guideCharacter,
                            showGuide: widget.showGuide,
                            strokeWidth: widget.strokeWidth,
                            strokeColor: inkColor,
                            gridColor: gridColor,
                            guideColor: guideColor,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HandwritingPainter extends CustomPainter {
  const _HandwritingPainter({
    required this.strokes,
    required this.revision,
    required this.guideCharacter,
    required this.showGuide,
    required this.strokeWidth,
    required this.strokeColor,
    required this.gridColor,
    required this.guideColor,
  });

  final List<List<Offset>> strokes;
  final int revision;
  final String? guideCharacter;
  final bool showGuide;
  final double strokeWidth;
  final Color strokeColor;
  final Color gridColor;
  final Color guideColor;

  @override
  void paint(Canvas canvas, Size size) {
    _paintMizigeGrid(canvas, size);

    if (showGuide && guideCharacter != null && guideCharacter!.isNotEmpty) {
      _paintGuideCharacter(canvas, size, guideCharacter!);
    }

    final inkPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    final dotPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, strokeWidth / 2, dotPaint);
        continue;
      }

      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length - 1; i++) {
        final mid = Offset(
          (stroke[i].dx + stroke[i + 1].dx) / 2,
          (stroke[i].dy + stroke[i + 1].dy) / 2,
        );
        path.quadraticBezierTo(stroke[i].dx, stroke[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(stroke.last.dx, stroke.last.dy);
      canvas.drawPath(path, inkPaint);
    }
  }

  void _paintMizigeGrid(Canvas canvas, Size size) {
    final centerPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.0;
    final diagPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.4)
      ..strokeWidth = 0.8;

    // Cross lines (horizontal + vertical center)
    _drawDashedLine(
      canvas,
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      centerPaint,
    );
    _drawDashedLine(
      canvas,
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      centerPaint,
    );

    // Diagonal Mǐzìgé guides
    _drawDashedLine(
      canvas,
      Offset.zero,
      Offset(size.width, size.height),
      diagPaint,
    );
    _drawDashedLine(
      canvas,
      Offset(size.width, 0),
      Offset(0, size.height),
      diagPaint,
    );
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dashLength = 6.0;
    const gapLength = 5.0;
    final total = (end - start).distance;
    if (total <= 0) return;
    final direction = (end - start) / total;
    var current = 0.0;
    while (current < total) {
      final segEnd = (current + dashLength).clamp(0.0, total);
      canvas.drawLine(
        start + direction * current,
        start + direction * segEnd,
        paint,
      );
      current += dashLength + gapLength;
    }
  }

  void _paintGuideCharacter(Canvas canvas, Size size, String char) {
    final shortest = size.shortestSide;
    final textPainter = TextPainter(
      text: TextSpan(
        text: char,
        style: TextStyle(
          fontSize: shortest * 0.72,
          color: guideColor,
          height: 1.0,
          fontWeight: FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width);

    final offset = Offset(
      (size.width - textPainter.width) / 2,
      (size.height - textPainter.height) / 2,
    );
    textPainter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _HandwritingPainter oldDelegate) {
    return oldDelegate.revision != revision ||
        oldDelegate.guideCharacter != guideCharacter ||
        oldDelegate.showGuide != showGuide ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.guideColor != guideColor;
  }
}
