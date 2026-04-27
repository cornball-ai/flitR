// flitR Phase 0/2 windowed embedder, software-render + GL blit edition.
//
// Engine runs in software mode and writes BGRA buffers to a staging area on
// its render thread. The main thread owns the GLFW window and the only GL
// context, polls events, and blits the latest buffer to the screen with
// glDrawPixels. Engine threads never touch GL, which sidesteps the
// GrGLExtensions::init race we hit when handing GL contexts to the engine.
//
// usage: flitR_window <scene_json> <assets_dir> <icu_data>

#include "flutter_embedder.h"

#include <GL/gl.h>
#include <GLFW/glfw3.h>

#include <atomic>
#include <chrono>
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

struct WindowState {
  std::mutex mu;
  std::vector<uint8_t> staging;  // BGRA pixels straight from the engine
  size_t width = 0;
  size_t height = 0;
  bool dirty = false;
  GLFWwindow* window = nullptr;
  FlutterEngine engine = nullptr;
};

bool SoftwareSurfacePresent(void* user_data,
                             const void* allocation,
                             size_t row_bytes,
                             size_t height) {
  auto* w = static_cast<WindowState*>(user_data);
  const auto* src = static_cast<const uint8_t*>(allocation);
  {
    std::lock_guard<std::mutex> lock(w->mu);
    w->staging.assign(src, src + row_bytes * height);
    w->width = row_bytes / 4;
    w->height = height;
    w->dirty = true;
  }
  // Kick the main thread out of glfwWaitEvents so it blits without waiting
  // for an unrelated input event.
  glfwPostEmptyEvent();
  return true;
}

void SendWindowMetrics(WindowState* w) {
  int fb_w = 0;
  int fb_h = 0;
  glfwGetFramebufferSize(w->window, &fb_w, &fb_h);
  FlutterWindowMetricsEvent metrics = {};
  metrics.struct_size = sizeof(FlutterWindowMetricsEvent);
  metrics.width = static_cast<size_t>(fb_w);
  metrics.height = static_cast<size_t>(fb_h);
  metrics.pixel_ratio = 1.0;
  FlutterEngineSendWindowMetricsEvent(w->engine, &metrics);
}

void OnFramebufferSize(GLFWwindow* window, int /*width*/, int /*height*/) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr || w->engine == nullptr) return;
  SendWindowMetrics(w);
}

void OnGlfwError(int code, const char* description) {
  std::fprintf(stderr, "GLFW error %d: %s\n", code, description);
}

std::string ReadFile(const std::string& path) {
  std::ifstream in(path, std::ios::binary);
  std::ostringstream ss;
  ss << in.rdbuf();
  return ss.str();
}

// Quick-and-dirty width/height sniffer so the window opens at the scene's
// declared size. Real JSON parsing would be cleaner, but the wire format is
// our own and we control its shape; revisit when scenes get nested.
struct SceneSize {
  int width = 800;
  int height = 600;
};

SceneSize SniffSize(const std::string& json) {
  SceneSize s;
  auto find = [&](const char* key, int& out) {
    const std::string needle = std::string("\"") + key + "\"";
    size_t pos = json.find(needle);
    if (pos == std::string::npos) return;
    pos = json.find(':', pos);
    if (pos == std::string::npos) return;
    ++pos;
    while (pos < json.size() && (json[pos] == ' ' || json[pos] == '\t')) ++pos;
    char* end = nullptr;
    const double v = std::strtod(json.c_str() + pos, &end);
    if (end != json.c_str() + pos && v > 0) out = static_cast<int>(v);
  };
  find("width", s.width);
  find("height", s.height);
  return s;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 4) {
    std::fprintf(stderr,
                 "usage: %s <scene_json> <assets_dir> <icu_data>\n",
                 argv[0]);
    return 64;
  }

  const std::string scene_json_path = argv[1];
  const std::string assets_path = argv[2];
  const std::string icu_data_path = argv[3];

  const std::string scene_json = ReadFile(scene_json_path);
  if (scene_json.empty()) {
    std::fprintf(stderr, "Failed to read scene JSON: %s\n",
                 scene_json_path.c_str());
    return 1;
  }

  glfwSetErrorCallback(OnGlfwError);
  if (!glfwInit()) {
    std::fprintf(stderr, "glfwInit failed\n");
    return 1;
  }

  const SceneSize size = SniffSize(scene_json);

  // Default GL profile (compatibility) so glDrawPixels is available.
  glfwWindowHint(GLFW_VISIBLE, GLFW_TRUE);
  GLFWwindow* window =
      glfwCreateWindow(size.width, size.height, "flitR", nullptr, nullptr);
  if (window == nullptr) {
    std::fprintf(stderr, "glfwCreateWindow failed\n");
    glfwTerminate();
    return 1;
  }
  glfwMakeContextCurrent(window);
  glfwSwapInterval(1);

  WindowState ws;
  ws.window = window;
  glfwSetWindowUserPointer(window, &ws);
  glfwSetFramebufferSizeCallback(window, OnFramebufferSize);

  FlutterRendererConfig renderer = {};
  renderer.type = kSoftware;
  renderer.software.struct_size = sizeof(FlutterSoftwareRendererConfig);
  renderer.software.surface_present_callback = SoftwareSurfacePresent;

  FlutterProjectArgs args = {};
  args.struct_size = sizeof(FlutterProjectArgs);
  args.assets_path = assets_path.c_str();
  args.icu_data_path = icu_data_path.c_str();

  FlutterEngineResult result = FlutterEngineRun(FLUTTER_ENGINE_VERSION,
                                                 &renderer, &args, &ws,
                                                 &ws.engine);
  if (result != kSuccess || ws.engine == nullptr) {
    std::fprintf(stderr, "FlutterEngineRun failed: %d\n", result);
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }
  SendWindowMetrics(&ws);

  FlutterPlatformMessage msg = {};
  msg.struct_size = sizeof(FlutterPlatformMessage);
  msg.channel = "flitR/scene";
  msg.message = reinterpret_cast<const uint8_t*>(scene_json.data());
  msg.message_size = scene_json.size();

  bool first_frame_seen = false;
  auto last_send = std::chrono::steady_clock::now() - std::chrono::seconds(1);
  std::vector<uint8_t> last_pixels;
  size_t last_w = 0;
  size_t last_h = 0;

  while (!glfwWindowShouldClose(window)) {
    if (!first_frame_seen) {
      const auto now = std::chrono::steady_clock::now();
      if (now - last_send >= std::chrono::milliseconds(50)) {
        FlutterEngineSendPlatformMessage(ws.engine, &msg);
        last_send = now;
      }
    }

    glfwWaitEventsTimeout(0.016);

    bool have_new = false;
    {
      std::lock_guard<std::mutex> lock(ws.mu);
      if (ws.dirty) {
        last_pixels = std::move(ws.staging);
        ws.staging.clear();
        last_w = ws.width;
        last_h = ws.height;
        ws.dirty = false;
        have_new = true;
        first_frame_seen = true;
      }
    }

    int fb_w = 0;
    int fb_h = 0;
    glfwGetFramebufferSize(window, &fb_w, &fb_h);
    glViewport(0, 0, fb_w, fb_h);

    if (last_pixels.empty()) {
      // Pre-frame: a visible color makes it obvious if the window is alive
      // but the engine hasn't delivered yet.
      glClearColor(0.05f, 0.05f, 0.10f, 1.0f);
      glClear(GL_COLOR_BUFFER_BIT);
    } else {
      glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
      glClear(GL_COLOR_BUFFER_BIT);
      // glDrawPixels draws bottom-up by default; flip Y via PixelZoom and
      // raster-pos at the top-left of clip space.
      glPixelZoom(1.0f, -1.0f);
      glRasterPos2f(-1.0f, 1.0f);
      glDrawPixels(static_cast<GLsizei>(last_w),
                   static_cast<GLsizei>(last_h),
                   GL_BGRA,
                   GL_UNSIGNED_BYTE,
                   last_pixels.data());
      (void)have_new;
    }
    glfwSwapBuffers(window);
  }

  FlutterEngineShutdown(ws.engine);
  glfwDestroyWindow(window);
  glfwTerminate();
  return 0;
}
