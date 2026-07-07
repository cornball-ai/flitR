// flitR Phase 2 spike: software-rendered scene from a JSON file.
//
// Reads a scene JSON, starts the Flutter Engine in software-rendering mode,
// sends the scene over the "flitR/scene" platform channel to the Dart shim,
// captures the next presented frame, and writes it to PNG.
//
// usage: flitR_spike <scene_json> <assets_dir> <icu_data> <output_png>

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
#include <fstream>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace {

struct FrameCapture {
  std::mutex mu;
  std::condition_variable cv;
  std::vector<uint8_t> pixels;
  size_t width = 0;
  size_t height = 0;
  bool ready = false;
};

bool SoftwareSurfacePresent(void* user_data,
                             const void* allocation,
                             size_t row_bytes,
                             size_t height) {
  auto* capture = static_cast<FrameCapture*>(user_data);
  const auto* src = static_cast<const uint8_t*>(allocation);

  std::lock_guard<std::mutex> lock(capture->mu);
  capture->pixels.assign(src, src + row_bytes * height);
  capture->width = row_bytes / 4;
  capture->height = height;
  capture->ready = true;
  capture->cv.notify_one();
  return true;
}

std::string ReadFile(const std::string& path) {
  std::ifstream in(path, std::ios::binary);
  std::ostringstream ss;
  ss << in.rdbuf();
  return ss.str();
}

// Best-effort scene-size sniffer so the engine knows the canvas size before
// the first present. The shim itself uses width/height for clipping; the
// engine uses the window metrics for buffer allocation.
struct SceneSize {
  size_t width = 800;
  size_t height = 600;
};

SceneSize SniffSize(const std::string& json) {
  SceneSize s;
  auto find_num = [&](const char* key, size_t& out) {
    const std::string needle = std::string("\"") + key + "\"";
    size_t pos = json.find(needle);
    if (pos == std::string::npos) return;
    pos = json.find(':', pos);
    if (pos == std::string::npos) return;
    ++pos;
    while (pos < json.size() && (json[pos] == ' ' || json[pos] == '\t')) ++pos;
    char* end = nullptr;
    double v = std::strtod(json.c_str() + pos, &end);
    if (end != json.c_str() + pos && v > 0) {
      out = static_cast<size_t>(v);
    }
  };
  find_num("width", s.width);
  find_num("height", s.height);
  return s;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 5) {
    std::fprintf(stderr,
                 "usage: %s <scene_json> <assets_dir> <icu_data> "
                 "<output_png>\n",
                 argv[0]);
    return 64;
  }

  const std::string scene_json_path = argv[1];
  const std::string assets_path = argv[2];
  const std::string icu_data_path = argv[3];
  const std::string output_png = argv[4];

  const std::string scene_json = ReadFile(scene_json_path);
  if (scene_json.empty()) {
    std::fprintf(stderr, "Failed to read scene JSON: %s\n",
                 scene_json_path.c_str());
    return 1;
  }
  const SceneSize size = SniffSize(scene_json);

  FrameCapture capture;

  FlutterRendererConfig renderer = {};
  renderer.type = kSoftware;
  renderer.software.struct_size = sizeof(FlutterSoftwareRendererConfig);
  renderer.software.surface_present_callback = SoftwareSurfacePresent;

  FlutterProjectArgs args = {};
  args.struct_size = sizeof(FlutterProjectArgs);
  args.assets_path = assets_path.c_str();
  args.icu_data_path = icu_data_path.c_str();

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
  metrics.width = size.width;
  metrics.height = size.height;
  metrics.pixel_ratio = 1.0;
  FlutterEngineSendWindowMetricsEvent(engine, &metrics);

  // Hand the scene to the Dart shim. The shim schedules a frame in response.
  // Messages sent on the main (platform) thread before the Dart isolate is
  // ready get silently dropped, so retry until we see a frame. The embedder
  // API has no public "isolate ready" signal that's cleaner than this.
  FlutterPlatformMessage msg = {};
  msg.struct_size = sizeof(FlutterPlatformMessage);
  msg.channel = "flitR/scene";
  msg.message = reinterpret_cast<const uint8_t*>(scene_json.data());
  msg.message_size = scene_json.size();

  {
    std::unique_lock<std::mutex> lock(capture.mu);
    const auto deadline = std::chrono::steady_clock::now() +
                          std::chrono::seconds(10);
    while (!capture.ready) {
      if (std::chrono::steady_clock::now() >= deadline) {
        std::fprintf(stderr, "Timed out waiting for first frame\n");
        FlutterEngineShutdown(engine);
        return 1;
      }
      lock.unlock();
      FlutterEngineSendPlatformMessage(engine, &msg);
      lock.lock();
      capture.cv.wait_for(lock, std::chrono::milliseconds(50),
                           [&] { return capture.ready; });
    }

    // Async ops (image decodes) schedule follow-up frames after the
    // first present. Settle briefly and keep the LAST presented frame
    // so the output reflects completed decodes, not placeholders.
    const auto settle = std::chrono::steady_clock::now() +
                        std::chrono::milliseconds(1200);
    while (std::chrono::steady_clock::now() < settle) {
      capture.cv.wait_for(lock, std::chrono::milliseconds(100));
    }
  }

  FlutterEngineShutdown(engine);

  // Native 32-bit pixel format on little-endian Linux is BGRA in memory.
  for (size_t i = 0; i + 4 <= capture.pixels.size(); i += 4) {
    std::swap(capture.pixels[i], capture.pixels[i + 2]);
  }

  if (!stbi_write_png(output_png.c_str(),
                      static_cast<int>(capture.width),
                      static_cast<int>(capture.height),
                      4,
                      capture.pixels.data(),
                      static_cast<int>(capture.width * 4))) {
    std::fprintf(stderr, "stbi_write_png failed for %s\n", output_png.c_str());
    return 1;
  }

  std::printf("Wrote %s (%zux%zu)\n", output_png.c_str(), capture.width,
              capture.height);
  return 0;
}
