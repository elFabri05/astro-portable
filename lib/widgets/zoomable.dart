import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Pinch to zoom, drag to pan while zoomed, double-tap to reset.
///
/// Works inside a scroll view: at normal size a one-finger drag still scrolls
/// the page, but two fingers always zoom. (InteractiveViewer would lose
/// vertical pinches to the scroll view.)
class Zoomable extends StatefulWidget {
  final Widget child;
  final double maxScale;

  const Zoomable({super.key, required this.child, this.maxScale = 6});

  @override
  State<Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<Zoomable> {
  double _scale = 1;
  Offset _offset = Offset.zero;

  double _startScale = 1;
  Offset _anchor = Offset.zero; // child point under the fingers

  void _onStart(ScaleStartDetails d) {
    _startScale = _scale;
    _anchor = (d.localFocalPoint - _offset) / _scale;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    setState(() {
      _scale = (_startScale * d.scale).clamp(1.0, widget.maxScale);
      _offset = d.localFocalPoint - _anchor * _scale;
    });
  }

  void _reset() => setState(() {
        _scale = 1;
        _offset = Offset.zero;
      });

  /// Keeps the child covering the whole viewport.
  Offset _clamp(Offset o, Size size) => Offset(
        o.dx.clamp(size.width * (1 - _scale), 0.0),
        o.dy.clamp(size.height * (1 - _scale), 0.0),
      );

  @override
  Widget build(BuildContext context) {
    final zoomed = _scale > 1;
    return LayoutBuilder(builder: (context, constraints) {
      _offset = _clamp(_offset, constraints.biggest);
      return RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _PinchRecognizer:
              GestureRecognizerFactoryWithHandlers<_PinchRecognizer>(
            _PinchRecognizer.new,
            (r) => r
              ..onStart = _onStart
              ..onUpdate = _onUpdate
              // While zoomed, a smaller slop than the page's lets a
              // one-finger drag pan the child instead of scrolling.
              ..gestureSettings = zoomed
                  ? const DeviceGestureSettings(touchSlop: 3)
                  : MediaQuery.gestureSettingsOf(context),
          ),
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
            DoubleTapGestureRecognizer.new,
            (r) => r.onDoubleTap = _reset,
          ),
        },
        child: ClipRect(
          child: Transform(
            transform: Matrix4.identity()
              ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
              ..scaleByDouble(_scale, _scale, 1, 1),
            child: widget.child,
          ),
        ),
      );
    });
  }
}

/// Claims the gesture as soon as a second finger touches down.
class _PinchRecognizer extends ScaleGestureRecognizer {
  final _pointers = <int>{};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pointers.add(event.pointer);
    if (_pointers.length >= 2) resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
    }
    super.handleEvent(event);
  }

  @override
  void rejectGesture(int pointer) {
    _pointers.remove(pointer);
    super.rejectGesture(pointer);
  }
}
