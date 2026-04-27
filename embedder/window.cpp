// flitR Phase 0 spike (windowed): GLFW + OpenGL Flutter Engine embedder.
//
// Status: NOT WORKING. Crashes inside GrGLExtensions::init with both the
// rasterizer and io threads racing on GL context setup (see backtrace in
// the original commit message). Needs either a custom task runner that
// funnels engine work onto a single thread, or a software-render + main-
// thread texture-blit path. Kept in the tree because the GLFW + embedder
// scaffolding is reusable; revisit once the threading model is decided.

#include "flutter_embedder.h"

#include <GLFW/glfw3.h>
#include <X11/Xlib.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

namespace {

struct EmbedderContext {
  GLFWwindow* window = nullptr;
  GLFWwindow* resource_window = nullptr;
  FlutterEngine engine = nullptr;
};

bool MakeCurrent(void* user_data) {
  glfwMakeContextCurrent(static_cast<EmbedderContext*>(user_data)->window);
  return true;
}

bool ClearCurrent(void* /*user_data*/) {
  glfwMakeContextCurrent(nullptr);
  return true;
}

bool Present(void* user_data) {
  glfwSwapBuffers(static_cast<EmbedderContext*>(user_data)->window);
  return true;
}

uint32_t FboCallback(void* /*user_data*/) {
  return 0;  // default framebuffer
}

bool MakeResourceCurrent(void* user_data) {
  glfwMakeContextCurrent(
      static_cast<EmbedderContext*>(user_data)->resource_window);
  return true;
}

void* GlProcResolver(void* /*user_data*/, const char* name) {
  return reinterpret_cast<void*>(glfwGetProcAddress(name));
}

void OnFramebufferSize(GLFWwindow* window, int width, int height) {
  auto* ctx = static_cast<EmbedderContext*>(glfwGetWindowUserPointer(window));
  if (ctx == nullptr || ctx->engine == nullptr) {
    return;
  }
  FlutterWindowMetricsEvent metrics = {};
  metrics.struct_size = sizeof(FlutterWindowMetricsEvent);
  metrics.width = static_cast<size_t>(width);
  metrics.height = static_cast<size_t>(height);
  metrics.pixel_ratio = 1.0;
  FlutterEngineSendWindowMetricsEvent(ctx->engine, &metrics);
}

void OnGlfwError(int code, const char* description) {
  std::fprintf(stderr, "GLFW error %d: %s\n", code, description);
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 3) {
    std::fprintf(stderr, "usage: %s <assets_dir> <icu_data_path>\n", argv[0]);
    return 64;
  }

  const std::string assets_path = argv[1];
  const std::string icu_data_path = argv[2];

  // X11 needs explicit thread-init before any GLFW/X calls if we want the
  // engine's render thread to share GL context with main thread safely.
  XInitThreads();

  glfwSetErrorCallback(OnGlfwError);
  if (!glfwInit()) {
    std::fprintf(stderr, "glfwInit failed\n");
    return 1;
  }

  glfwWindowHint(GLFW_CLIENT_API, GLFW_OPENGL_API);
  glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, 3);
  glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, 3);
  glfwWindowHint(GLFW_OPENGL_PROFILE, GLFW_OPENGL_CORE_PROFILE);
  glfwWindowHint(GLFW_VISIBLE, GLFW_TRUE);

  GLFWwindow* window =
      glfwCreateWindow(800, 600, "flitR Phase 0", nullptr, nullptr);
  if (window == nullptr) {
    std::fprintf(stderr, "glfwCreateWindow failed\n");
    glfwTerminate();
    return 1;
  }

  // Hidden 1x1 window for the resource context. Shares its GL state with the
  // main window so the engine can do async texture uploads from a background
  // thread while the render thread holds the main context.
  glfwWindowHint(GLFW_VISIBLE, GLFW_FALSE);
  GLFWwindow* resource_window =
      glfwCreateWindow(1, 1, "flitR-resource", nullptr, window);
  glfwWindowHint(GLFW_VISIBLE, GLFW_TRUE);
  if (resource_window == nullptr) {
    std::fprintf(stderr, "glfwCreateWindow (resource) failed\n");
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }

  // Release the context on the main thread so the engine render thread can
  // claim it via the make_current callback.
  glfwMakeContextCurrent(window);
  glfwMakeContextCurrent(nullptr);

  EmbedderContext ctx;
  ctx.window = window;
  ctx.resource_window = resource_window;
  glfwSetWindowUserPointer(window, &ctx);
  glfwSetFramebufferSizeCallback(window, OnFramebufferSize);

  FlutterRendererConfig renderer = {};
  renderer.type = kOpenGL;
  renderer.open_gl.struct_size = sizeof(FlutterOpenGLRendererConfig);
  renderer.open_gl.make_current = MakeCurrent;
  renderer.open_gl.clear_current = ClearCurrent;
  renderer.open_gl.present = Present;
  renderer.open_gl.fbo_callback = FboCallback;
  renderer.open_gl.make_resource_current = MakeResourceCurrent;
  renderer.open_gl.gl_proc_resolver = GlProcResolver;

  FlutterProjectArgs args = {};
  args.struct_size = sizeof(FlutterProjectArgs);
  args.assets_path = assets_path.c_str();
  args.icu_data_path = icu_data_path.c_str();

  FlutterEngineResult result = FlutterEngineRun(FLUTTER_ENGINE_VERSION,
                                                 &renderer, &args, &ctx,
                                                 &ctx.engine);
  if (result != kSuccess || ctx.engine == nullptr) {
    std::fprintf(stderr, "FlutterEngineRun failed: %d\n", result);
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }

  int fb_w = 0;
  int fb_h = 0;
  glfwGetFramebufferSize(window, &fb_w, &fb_h);
  OnFramebufferSize(window, fb_w, fb_h);

  while (!glfwWindowShouldClose(window)) {
    glfwWaitEventsTimeout(0.016);
  }

  FlutterEngineShutdown(ctx.engine);
  glfwDestroyWindow(resource_window);
  glfwDestroyWindow(window);
  glfwTerminate();
  return 0;
}
