// Universal scene-renderer Dart shim for flitR.
//
// This file is the only Dart in the project. It is compiled to a kernel_blob.bin
// at flitR build time and shipped as part of the engine bundle. R authors
// never touch it; it has no logic of its own beyond translating draw commands
// from the host (C++) into dart:ui calls.
//
// Wire protocol (channel "flitR/scene"):
//   {
//     "width":  Number,                        // logical width
//     "height": Number,                        // logical height
//     "ops": [                                 // draw commands, in order
//       {"op": "clear", "color": "#RRGGBBAA"},
//       {"op": "rect",  "x": N, "y": N, "w": N, "h": N, "color": "#RRGGBBAA"},
//       {"op": "text",  "x": N, "y": N, "text": String,
//                       "size": N, "color": "#RRGGBBAA"}
//     ]
//   }
//
// On a control message of "flitR/ready" with an empty body, the shim sends
// back an empty reply so the host knows it can start pushing scenes. After
// receiving a scene the shim schedules a frame and renders it.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

const String _sceneChannel = 'flitR/scene';
const String _readyChannel = 'flitR/ready';

Map<String, dynamic>? _pendingScene;

// Decoded images keyed by their base64 payload. Bounded FIFO: plots
// re-render with fresh payloads, so old entries must be disposed or
// the engine leaks a bitmap per frame.
const int _imageCacheMax = 8;
final Map<String, ui.Image> _imageCache = <String, ui.Image>{};
final List<String> _imageCacheOrder = <String>[];
final Set<String> _imageDecoding = <String>{};

void main() {
  ui.PlatformDispatcher.instance.onPlatformMessage = _onPlatformMessage;
  ui.PlatformDispatcher.instance.onBeginFrame = _onBeginFrame;
}

void _onPlatformMessage(
  String name,
  ByteData? data,
  ui.PlatformMessageResponseCallback? reply,
) {
  if (name == _readyChannel) {
    if (reply != null) {
      reply(ByteData(0));
    }
    return;
  }
  if (name == _sceneChannel) {
    if (data == null) {
      if (reply != null) reply(ByteData(0));
      return;
    }
    try {
      final String text = utf8.decode(data.buffer.asUint8List(
          data.offsetInBytes, data.lengthInBytes));
      final Map<String, dynamic> scene =
          jsonDecode(text) as Map<String, dynamic>;
      _pendingScene = scene;
      ui.PlatformDispatcher.instance.scheduleFrame();
    } catch (e) {
      // Swallow malformed scenes; the host can recover by sending another.
    }
    if (reply != null) reply(ByteData(0));
    return;
  }
  if (reply != null) reply(ByteData(0));
}

void _onBeginFrame(Duration timeStamp) {
  final Map<String, dynamic>? scene = _pendingScene;
  if (scene == null) return;

  final ui.FlutterView view = ui.PlatformDispatcher.instance.views.first;
  final ui.Size physical = view.physicalSize;
  final double width = (scene['width'] as num?)?.toDouble() ?? physical.width;
  final double height = (scene['height'] as num?)?.toDouble() ?? physical.height;

  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, width, height),
  );

  final List<dynamic> ops = (scene['ops'] as List<dynamic>?) ?? <dynamic>[];
  for (final dynamic raw in ops) {
    if (raw is! Map<String, dynamic>) continue;
    _runOp(canvas, raw);
  }

  final ui.Picture picture = recorder.endRecording();
  final ui.SceneBuilder builder = ui.SceneBuilder();
  builder.addPicture(ui.Offset.zero, picture);
  final ui.Scene built = builder.build();
  view.render(built);
  built.dispose();
  picture.dispose();
}

void _runOp(ui.Canvas canvas, Map<String, dynamic> op) {
  final String type = op['op'] as String? ?? '';
  switch (type) {
    case 'clear':
      canvas.drawPaint(ui.Paint()..color = _color(op['color']));
      break;
    case 'rect':
      canvas.drawRect(
        ui.Rect.fromLTWH(
          (op['x'] as num).toDouble(),
          (op['y'] as num).toDouble(),
          (op['w'] as num).toDouble(),
          (op['h'] as num).toDouble(),
        ),
        ui.Paint()..color = _color(op['color']),
      );
      break;
    case 'rrect':
      final ui.RRect rr = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(
          (op['x'] as num).toDouble(),
          (op['y'] as num).toDouble(),
          (op['w'] as num).toDouble(),
          (op['h'] as num).toDouble(),
        ),
        ui.Radius.circular((op['r'] as num?)?.toDouble() ?? 0.0),
      );
      if (op['color'] != null) {
        canvas.drawRRect(rr, ui.Paint()..color = _color(op['color']));
      }
      if (op['border'] != null) {
        canvas.drawRRect(
          rr,
          ui.Paint()
            ..color = _color(op['border'])
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = (op['bw'] as num?)?.toDouble() ?? 1.0,
        );
      }
      break;
    case 'image':
      final String data = (op['data'] as String?) ?? '';
      final ui.Rect dst = ui.Rect.fromLTWH(
        (op['x'] as num).toDouble(),
        (op['y'] as num).toDouble(),
        (op['w'] as num).toDouble(),
        (op['h'] as num).toDouble(),
      );
      final ui.Image? img = _imageCache[data];
      if (img != null) {
        canvas.drawImageRect(
          img,
          ui.Rect.fromLTWH(
              0, 0, img.width.toDouble(), img.height.toDouble()),
          dst,
          ui.Paint(),
        );
      } else {
        // Placeholder while the async decode runs; the completed
        // decode schedules a frame and the held scene redraws with
        // the real bitmap.
        canvas.drawRect(dst, ui.Paint()..color = const ui.Color(0x11000000));
        _decodeImage(data);
      }
      break;
    case 'text':
      final String txt = (op['text'] as String?) ?? '';
      final double size = (op['size'] as num?)?.toDouble() ?? 14.0;
      final ui.ParagraphBuilder pb = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: ui.TextAlign.left,
        fontSize: size,
      ));
      pb.pushStyle(ui.TextStyle(color: _color(op['color'])));
      pb.addText(txt);
      final ui.Paragraph paragraph = pb.build();
      paragraph.layout(ui.ParagraphConstraints(width: 1e9));
      canvas.drawParagraph(
        paragraph,
        ui.Offset(
          (op['x'] as num).toDouble(),
          (op['y'] as num).toDouble(),
        ),
      );
      _sendMeasurement(txt, size,
          paragraph.longestLine, paragraph.height);
      paragraph.dispose();
      break;
    default:
      break;
  }
}

void _decodeImage(String data) {
  if (data.isEmpty || _imageDecoding.contains(data)) return;
  _imageDecoding.add(data);
  try {
    final Uint8List bytes = base64Decode(data);
    ui.instantiateImageCodec(bytes).then((ui.Codec codec) async {
      final ui.FrameInfo frame = await codec.getNextFrame();
      codec.dispose();
      _imageCache[data] = frame.image;
      _imageCacheOrder.add(data);
      while (_imageCacheOrder.length > _imageCacheMax) {
        final String oldest = _imageCacheOrder.removeAt(0);
        _imageCache.remove(oldest)?.dispose();
      }
      _imageDecoding.remove(data);
      ui.PlatformDispatcher.instance.scheduleFrame();
    }).catchError((Object e) {
      _imageDecoding.remove(data);
    });
  } catch (e) {
    _imageDecoding.remove(data);
  }
}

// Sends a single text measurement back to the host. Fire-and-forget;
// the host caches results and uses them on the next rebuild.
void _sendMeasurement(String text, double size, double width, double height) {
  final String escaped = text
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('\n', '\\n');
  final String json =
      '{"text":"${escaped}","size":${size},'
      '"width":${width.toStringAsFixed(2)},'
      '"height":${height.toStringAsFixed(2)}}';
  final ByteData data = ByteData.sublistView(
      Uint8List.fromList(utf8.encode(json)));
  ui.PlatformDispatcher.instance.sendPlatformMessage(
      'flitR/measurements', data, null);
}

ui.Color _color(dynamic raw) {
  if (raw is! String) return const ui.Color(0xFF000000);
  String s = raw;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = '${s}FF';  // assume opaque if alpha omitted
  if (s.length != 8) return const ui.Color(0xFF000000);
  final int rgba = int.tryParse(s, radix: 16) ?? 0xFF000000;
  // Convert RGBA to ARGB for ui.Color.
  final int r = (rgba >> 24) & 0xFF;
  final int g = (rgba >> 16) & 0xFF;
  final int b = (rgba >> 8) & 0xFF;
  final int a = rgba & 0xFF;
  return ui.Color((a << 24) | (r << 16) | (g << 8) | b);
}
