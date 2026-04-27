// Universal scene-renderer Dart shim for flitR.
//
// This file is the only Dart in the project. It is compiled to a kernel_blob.bin
// at flitR build time and shipped as part of the engine bundle. R authors
// never touch it; it has no logic of its own beyond translating draw commands
// from the host (C++) into dart:ui calls.
//
// Phase 0 spike: hardcoded red rectangle, no platform-channel dispatch yet.
// That arrives in Phase 1+ once the C++ side has scene serialization.

import 'dart:ui' as ui;

void main() {
  ui.PlatformDispatcher.instance.onBeginFrame = _onBeginFrame;
  ui.PlatformDispatcher.instance.scheduleFrame();
}

void _onBeginFrame(Duration timeStamp) {
  final ui.FlutterView view = ui.PlatformDispatcher.instance.views.first;
  final ui.Size size = view.physicalSize;

  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, size.width, size.height),
  );

  // background: white
  canvas.drawPaint(ui.Paint()..color = const ui.Color(0xFFFFFFFF));

  // red rectangle, centered-ish
  canvas.drawRect(
    ui.Rect.fromLTWH(50, 50, 200, 120),
    ui.Paint()..color = const ui.Color(0xFFFF0000),
  );

  final ui.Picture picture = recorder.endRecording();
  final ui.SceneBuilder builder = ui.SceneBuilder();
  builder.addPicture(ui.Offset.zero, picture);

  final ui.Scene scene = builder.build();
  view.render(scene);
  scene.dispose();
  picture.dispose();
}
