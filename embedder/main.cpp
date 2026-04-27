// flitR Phase 0 spike: software-rendered single-frame embedder.
//
// Loads the Flutter Engine in software-rendering mode, runs the precompiled
// shim kernel, captures the first frame's pixel buffer, writes it to PNG.
// No window, no GL, no platform dependencies beyond libpthread + libdl.
//
// This is the smallest demonstration that the engine + Dart shim + C++
// embedder triangle works end-to-end.

#include "flutter_embedder.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "vendor/stb_image_write.h"

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

constexpr size_t kFrameWidth = 800;
constexpr size_t kFrameHeight = 600;

struct FrameCapture {
  std::mutex mu;
  std::condition_variable cv;
  std::vector<uint8_t> pixels;  // RGBA8, kFrameWidth * kFrameHeight * 4
  bool ready = false;
};

bool SoftwareSurfacePresent(void* user_data,
                             const void* allocation,
                             size_t row_bytes,
                             size_t height) {
  auto* capture = static_cast<FrameCapture*>(user_data);

  // Engine renders in 32-bit RGBA. row_bytes = width*4 unless padded.
  const auto* src = static_cast<const uint8_t*>(allocation);
  const size_t width = row_bytes / 4;

  std::lock_guard<std::mutex> lock(capture->mu);
  capture->pixels.assign(src, src + row_bytes * height);
  capture->ready = true;
  capture->cv.notify_one();

  // Suppress unused warnings; width informs assertions only.
  (void)width;
  return true;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 4) {
    std::fprintf(stderr,
                 "usage: %s <assets_dir> <icu_data_path> <output_png>\n",
                 argv[0]);
    return 64;
  }

  const std::string assets_path = argv[1];
  const std::string icu_data_path = argv[2];
  const std::string output_png = argv[3];

  FrameCapture capture;

  FlutterRendererConfig renderer = {};
  renderer.type = kSoftware;
  renderer.software.struct_size = sizeof(FlutterSoftwareRendererConfig);
  renderer.software.surface_present_callback = SoftwareSurfacePresent;

  FlutterProjectArgs args = {};
  args.struct_size = sizeof(FlutterProjectArgs);
  args.assets_path = assets_path.c_str();
  args.icu_data_path = icu_data_path.c_str();
  args.command_line_argc = 0;
  args.command_line_argv = nullptr;

  FlutterEngine engine = nullptr;
  FlutterEngineResult result =
      FlutterEngineRun(FLUTTER_ENGINE_VERSION, &renderer, &args, &capture,
                       &engine);

  if (result != kSuccess || engine == nullptr) {
    std::fprintf(stderr, "FlutterEngineRun failed: %d\n", result);
    return 1;
  }

  FlutterWindowMetricsEvent metrics = {};
  metrics.struct_size = sizeof(FlutterWindowMetricsEvent);
  metrics.width = kFrameWidth;
  metrics.height = kFrameHeight;
  metrics.pixel_ratio = 1.0;
  result = FlutterEngineSendWindowMetricsEvent(engine, &metrics);
  if (result != kSuccess) {
    std::fprintf(stderr, "SendWindowMetricsEvent failed: %d\n", result);
    FlutterEngineShutdown(engine);
    return 1;
  }

  // Wait up to 10s for the first frame.
  {
    std::unique_lock<std::mutex> lock(capture.mu);
    if (!capture.cv.wait_for(lock, std::chrono::seconds(10),
                              [&] { return capture.ready; })) {
      std::fprintf(stderr, "Timed out waiting for first frame\n");
      FlutterEngineShutdown(engine);
      return 1;
    }
  }

  FlutterEngineShutdown(engine);

  // The engine writes pixels in native 32-bit format, which on little-endian
  // platforms is BGRA8888 in memory. stbi_write_png expects RGBA byte order,
  // so swap R and B in place.
  for (size_t i = 0; i + 4 <= capture.pixels.size(); i += 4) {
    std::swap(capture.pixels[i], capture.pixels[i + 2]);
  }

  if (!stbi_write_png(output_png.c_str(),
                      static_cast<int>(kFrameWidth),
                      static_cast<int>(kFrameHeight),
                      4,
                      capture.pixels.data(),
                      static_cast<int>(kFrameWidth * 4))) {
    std::fprintf(stderr, "stbi_write_png failed for %s\n", output_png.c_str());
    return 1;
  }

  std::printf("Wrote %s (%zux%zu)\n", output_png.c_str(), kFrameWidth,
              kFrameHeight);
  return 0;
}
