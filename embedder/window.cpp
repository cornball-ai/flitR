// flitR persistent windowed embedder.
//
// Engine runs in software mode. Main thread owns the GLFW window, the GL
// context, and the engine's platform-message dispatch. A listener thread
// accepts a localhost TCP connection from the R session and reads
// length-prefixed JSON scene messages, handing each to the main thread via
// a pending slot guarded by a mutex.
//
// usage: flitR_window <assets_dir> <icu_data> <port_file>
//
// On startup the daemon binds 127.0.0.1:0, writes the kernel-assigned port
// to <port_file>, and listens. R reads the port and connects.

#include "flutter_embedder.h"

#include <GLFW/glfw3.h>

#ifdef _WIN32
  #include <winsock2.h>
  #include <ws2tcpip.h>
  #include <windows.h>
  #include <gl/gl.h>
  using socket_t = SOCKET;
  #ifndef SHUT_RDWR
    #define SHUT_RDWR SD_BOTH
  #endif
  #ifndef MSG_NOSIGNAL
    #define MSG_NOSIGNAL 0
  #endif
  #pragma comment(lib, "ws2_32.lib")
#else
  #include <GL/gl.h>
  #include <arpa/inet.h>
  #include <dlfcn.h>
  #include <fcntl.h>
  #include <netinet/in.h>
  #include <sys/socket.h>
  #include <unistd.h>
  using socket_t = int;
  #ifndef INVALID_SOCKET
    #define INVALID_SOCKET (-1)
  #endif
  inline int closesocket(int fd) { return ::close(fd); }
#endif

#ifdef __linux__
  #include <X11/Xlib.h>
#endif

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

// --- platform-shaped library loader ---------------------------------------

#ifdef _WIN32
using lib_handle_t = HMODULE;
inline lib_handle_t lib_open(const char* path) {
  return ::LoadLibraryA(path);
}
inline void* lib_sym(lib_handle_t h, const char* name) {
  return reinterpret_cast<void*>(::GetProcAddress(h, name));
}
inline void lib_close(lib_handle_t h) { ::FreeLibrary(h); }
inline std::string lib_error() {
  char buf[256];
  std::snprintf(buf, sizeof(buf), "LoadLibrary failed (code %lu)",
                static_cast<unsigned long>(::GetLastError()));
  return buf;
}
#else
using lib_handle_t = void*;
inline lib_handle_t lib_open(const char* path) {
  return ::dlopen(path, RTLD_NOW | RTLD_LOCAL);
}
inline void* lib_sym(lib_handle_t h, const char* name) {
  return ::dlsym(h, name);
}
inline void lib_close(lib_handle_t h) { ::dlclose(h); }
inline std::string lib_error() {
  const char* e = ::dlerror();
  return e ? std::string(e) : std::string("dlopen failed");
}
#endif

}  // namespace

namespace {

// Engine function table, populated via dlsym(FlutterEngineGetProcAddresses).
// Lets us link the embedder without a copy of libflutter_engine.so present
// at compile time -- CRAN can compile the C++ source on the user's machine,
// the engine library lands separately via install_engine().
FlutterEngineProcTable g_engine{};

struct WindowState {
  std::mutex mu;
  // Pixel buffer most-recently received from the engine.
  std::vector<uint8_t> staging;
  size_t width = 0;
  size_t height = 0;
  bool dirty = false;
  bool first_frame_seen = false;
  // Last cursor position emitted; throttle-by-pixel so we don't flood
  // the wire at 60+ events/sec when the user just sweeps the mouse.
  double last_cursor_x = -1e9;
  double last_cursor_y = -1e9;
  // Latest scene JSON received from the socket; sent to the engine from the
  // main loop. Kept around so we can re-send during the brief window where
  // the Dart isolate isn't ready to receive yet.
  std::vector<uint8_t> pending_scene;
  bool scene_dirty = false;
  std::chrono::steady_clock::time_point last_send{};
  GLFWwindow* window = nullptr;
  FlutterEngine engine = nullptr;
  // Set when the R client disconnects; main loop polls this and exits.
  std::atomic<bool> client_gone{false};
  // Outbound socket for sending events back to R. Guarded by client_mu.
  std::mutex client_mu;
  socket_t client_fd = INVALID_SOCKET;
  // Platform task runner state. Tasks queued by the engine; the main
  // loop drains them via FlutterEngineRunTask. Without this, the
  // platform_message_callback never fires for Dart -> host messages.
  std::thread::id platform_thread_id;
  std::mutex task_mu;
  struct DeferredTask {
    uint64_t target_time;
    FlutterTask task;
  };
  std::vector<DeferredTask> tasks;
  // Window size most-recently applied from a scene's width/height.
  int applied_w = 0;
  int applied_h = 0;
};

// Best-effort sniff of a scene's canvas size from the leading JSON, so the
// window can resize to match scene(width, height). width/height are emitted
// first by the R side, so a short prefix suffices.
struct SceneSize {
  size_t width = 0;
  size_t height = 0;
};

SceneSize SniffSceneSize(const std::vector<uint8_t>& buf) {
  const size_t n = std::min<size_t>(buf.size(), 512u);
  std::string json(reinterpret_cast<const char*>(buf.data()), n);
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
    if (end != json.c_str() + pos && v > 0) out = static_cast<size_t>(v);
  };
  find_num("width", s.width);
  find_num("height", s.height);
  return s;
}

// Custom platform task runner: runs_task_on_current_thread_callback returns
// true on the main thread, post_task_callback queues for the main loop to
// drain via FlutterEngineRunTask.
bool RunsTaskOnPlatformThread(void* user_data) {
  auto* w = static_cast<WindowState*>(user_data);
  return std::this_thread::get_id() == w->platform_thread_id;
}

void PostPlatformTask(FlutterTask task, uint64_t target_time,
                       void* user_data) {
  auto* w = static_cast<WindowState*>(user_data);
  {
    std::lock_guard<std::mutex> lock(w->task_mu);
    w->tasks.push_back({target_time, task});
  }
  glfwPostEmptyEvent();
}

void DrainPlatformTasks(WindowState* w) {
  const uint64_t now = g_engine.GetCurrentTime();
  std::vector<FlutterTask> ready;
  {
    std::lock_guard<std::mutex> lock(w->task_mu);
    auto split = std::partition(
        w->tasks.begin(), w->tasks.end(),
        [now](const WindowState::DeferredTask& t) {
          return t.target_time > now;
        });
    for (auto it = split; it != w->tasks.end(); ++it) {
      ready.push_back(it->task);
    }
    w->tasks.erase(split, w->tasks.end());
  }
  for (auto& t : ready) {
    g_engine.RunTask(w->engine, &t);
  }
}

// Sends a length-prefixed JSON message to the connected R client. Safe to
// call from any thread; if no client is connected the message is dropped.
void SendToClient(WindowState* w, const std::string& json) {
  std::lock_guard<std::mutex> lock(w->client_mu);
  if (w->client_fd == INVALID_SOCKET) return;
  const uint32_t len_be = htonl(static_cast<uint32_t>(json.size()));
  const int len_n = static_cast<int>(sizeof(len_be));
  const int body_n = static_cast<int>(json.size());
  if (::send(w->client_fd, reinterpret_cast<const char*>(&len_be),
              len_n, MSG_NOSIGNAL) != len_n ||
      ::send(w->client_fd, json.data(), body_n, MSG_NOSIGNAL) != body_n) {
    // Client died mid-write; let HandleClient discover it on its read loop.
  }
}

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
    w->first_frame_seen = true;
  }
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
  g_engine.SendWindowMetricsEvent(w->engine, &metrics);
}

void OnFramebufferSize(GLFWwindow* window, int /*width*/, int /*height*/) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr || w->engine == nullptr) return;
  SendWindowMetrics(w);
}

void OnMouseButton(GLFWwindow* window, int button, int action, int mods) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  double x = 0;
  double y = 0;
  glfwGetCursorPos(window, &x, &y);
  char buf[256];
  // Emit a "click" only on left-button press for the simple hit-test
  // case. Always also emit raw mouse_down / mouse_up so callers can
  // reconstruct drags and chords.
  if (action == GLFW_PRESS && button == GLFW_MOUSE_BUTTON_LEFT) {
    int n = std::snprintf(buf, sizeof(buf),
                           "{\"kind\":\"click\",\"x\":%.0f,\"y\":%.0f}",
                           x, y);
    if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
  }
  const char* kind = (action == GLFW_PRESS) ? "mouse_down" : "mouse_up";
  int n = std::snprintf(buf, sizeof(buf),
                         "{\"kind\":\"%s\",\"button\":%d,\"x\":%.0f,"
                         "\"y\":%.0f,\"mods\":%d}",
                         kind, button, x, y, mods);
  if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
}

void OnKey(GLFWwindow* window, int key, int scancode, int action, int mods) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  char buf[256];
  int n = std::snprintf(buf, sizeof(buf),
                         "{\"kind\":\"key\",\"key\":%d,\"scancode\":%d,"
                         "\"action\":%d,\"mods\":%d}",
                         key, scancode, action, mods);
  if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
}

void OnChar(GLFWwindow* window, unsigned int codepoint) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  char buf[64];
  int n = std::snprintf(buf, sizeof(buf),
                         "{\"kind\":\"char\",\"codepoint\":%u}", codepoint);
  if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
}

void OnScroll(GLFWwindow* window, double dx, double dy) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  double x = 0;
  double y = 0;
  glfwGetCursorPos(window, &x, &y);
  char buf[256];
  int n = std::snprintf(buf, sizeof(buf),
                         "{\"kind\":\"scroll\",\"x\":%.0f,\"y\":%.0f,"
                         "\"dx\":%.3f,\"dy\":%.3f}",
                         x, y, dx, dy);
  if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
}

void OnCursorPos(GLFWwindow* window, double x, double y) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  // Skip events with sub-pixel motion to keep the wire calm. Real moves
  // and drags still reach R.
  if (std::abs(x - w->last_cursor_x) < 1.0 &&
      std::abs(y - w->last_cursor_y) < 1.0) {
    return;
  }
  w->last_cursor_x = x;
  w->last_cursor_y = y;
  char buf[128];
  int n = std::snprintf(buf, sizeof(buf),
                         "{\"kind\":\"mouse_move\",\"x\":%.0f,\"y\":%.0f}",
                         x, y);
  if (n > 0) SendToClient(w, std::string(buf, static_cast<size_t>(n)));
}

void OnWindowClose(GLFWwindow* window) {
  auto* w = static_cast<WindowState*>(glfwGetWindowUserPointer(window));
  if (w == nullptr) return;
  SendToClient(w, "{\"kind\":\"close\"}");
}

// Forwards platform messages from Dart back to R. The shim sends one
// per measured text op on the "flitR/measurements" channel; we re-tag
// it as a kind="measurement" event so the host parser can route it
// like any other event.
void OnPlatformMessage(const FlutterPlatformMessage* msg, void* user_data) {
  auto* w = static_cast<WindowState*>(user_data);
  if (msg == nullptr || msg->channel == nullptr) return;
  if (std::strcmp(msg->channel, "flitR/measurements") == 0 &&
      msg->message_size >= 2 && msg->message[0] == '{') {
    std::string body(reinterpret_cast<const char*>(msg->message),
                      msg->message_size);
    std::string out = "{\"kind\":\"measurement\",";
    out.append(body, 1, std::string::npos);
    SendToClient(w, out);
  }
  if (msg->response_handle != nullptr) {
    g_engine.SendPlatformMessageResponse(w->engine, msg->response_handle,
                                              nullptr, 0);
  }
}

void OnGlfwError(int code, const char* description) {
  std::fprintf(stderr, "GLFW error %d: %s\n", code, description);
}

bool ReadAll(socket_t fd, void* buf, size_t n) {
  auto* p = static_cast<uint8_t*>(buf);
  while (n > 0) {
    int r = static_cast<int>(::recv(fd, reinterpret_cast<char*>(p),
                                      static_cast<int>(n), 0));
    if (r == 0) return false;  // EOF
    if (r < 0) {
#ifndef _WIN32
      if (errno == EINTR) continue;
#endif
      return false;
    }
    p += r;
    n -= static_cast<size_t>(r);
  }
  return true;
}

void HandleClient(socket_t client_fd, WindowState* w,
                   std::atomic<bool>* stop) {
  {
    std::lock_guard<std::mutex> lock(w->client_mu);
    w->client_fd = client_fd;
  }
  while (!stop->load(std::memory_order_relaxed)) {
    uint32_t len_be = 0;
    if (!ReadAll(client_fd, &len_be, sizeof(len_be))) break;
    const uint32_t len = ntohl(len_be);
    if (len == 0 || len > 64u * 1024u * 1024u) break;
    std::vector<uint8_t> payload(len);
    if (!ReadAll(client_fd, payload.data(), len)) break;

    {
      std::lock_guard<std::mutex> lock(w->mu);
      w->pending_scene = std::move(payload);
      w->scene_dirty = true;
      w->first_frame_seen = false;
    }
    glfwPostEmptyEvent();
  }
  {
    std::lock_guard<std::mutex> lock(w->client_mu);
    w->client_fd = INVALID_SOCKET;
  }
  w->client_gone.store(true, std::memory_order_relaxed);
  glfwPostEmptyEvent();
}

void ListenLoop(socket_t listen_fd, WindowState* w,
                 std::atomic<bool>* stop) {
  while (!stop->load(std::memory_order_relaxed)) {
    socket_t client = ::accept(listen_fd, nullptr, nullptr);
    if (client == INVALID_SOCKET) {
#ifndef _WIN32
      if (errno == EINTR) continue;
#endif
      return;
    }
    HandleClient(client, w, stop);
    closesocket(client);
  }
}

socket_t OpenListener(int* out_port) {
  socket_t fd = ::socket(AF_INET, SOCK_STREAM, 0);
  if (fd == INVALID_SOCKET) return INVALID_SOCKET;
  int yes = 1;
  ::setsockopt(fd, SOL_SOCKET, SO_REUSEADDR,
                reinterpret_cast<const char*>(&yes), sizeof(yes));
  sockaddr_in addr = {};
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  addr.sin_port = 0;
  if (::bind(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) < 0) {
    closesocket(fd);
    return INVALID_SOCKET;
  }
  if (::listen(fd, 4) < 0) {
    closesocket(fd);
    return INVALID_SOCKET;
  }
  socklen_t alen = sizeof(addr);
  if (::getsockname(fd, reinterpret_cast<sockaddr*>(&addr), &alen) < 0) {
    closesocket(fd);
    return INVALID_SOCKET;
  }
  *out_port = ntohs(addr.sin_port);
  return fd;
}

// --- modern-GL blit (replaces glDrawPixels for macOS / core-profile) ------

#ifndef GL_BGRA
#define GL_BGRA 0x80E1
#endif
#ifndef GL_READ_FRAMEBUFFER
#define GL_READ_FRAMEBUFFER 0x8CA8
#endif
#ifndef GL_DRAW_FRAMEBUFFER
#define GL_DRAW_FRAMEBUFFER 0x8CA9
#endif
#ifndef GL_COLOR_ATTACHMENT0
#define GL_COLOR_ATTACHMENT0 0x8CE0
#endif

using PFN_glGenFramebuffers = void (*)(GLsizei, GLuint*);
using PFN_glBindFramebuffer = void (*)(GLenum, GLuint);
using PFN_glFramebufferTexture2D = void (*)(GLenum, GLenum, GLenum,
                                             GLuint, GLint);
using PFN_glBlitFramebuffer = void (*)(GLint, GLint, GLint, GLint,
                                        GLint, GLint, GLint, GLint,
                                        GLbitfield, GLenum);

struct GLBlitter {
  PFN_glGenFramebuffers GenFramebuffers = nullptr;
  PFN_glBindFramebuffer BindFramebuffer = nullptr;
  PFN_glFramebufferTexture2D FramebufferTexture2D = nullptr;
  PFN_glBlitFramebuffer BlitFramebuffer = nullptr;
  GLuint texture = 0;
  GLuint fbo = 0;
  GLsizei tex_w = 0;
  GLsizei tex_h = 0;
};

// Loads the four FBO entry points via GLFW after a GL context is current.
// Returns true if all four resolved.
bool BlitterInit(GLBlitter* b) {
  b->GenFramebuffers = reinterpret_cast<PFN_glGenFramebuffers>(
      glfwGetProcAddress("glGenFramebuffers"));
  b->BindFramebuffer = reinterpret_cast<PFN_glBindFramebuffer>(
      glfwGetProcAddress("glBindFramebuffer"));
  b->FramebufferTexture2D = reinterpret_cast<PFN_glFramebufferTexture2D>(
      glfwGetProcAddress("glFramebufferTexture2D"));
  b->BlitFramebuffer = reinterpret_cast<PFN_glBlitFramebuffer>(
      glfwGetProcAddress("glBlitFramebuffer"));
  return b->GenFramebuffers && b->BindFramebuffer &&
         b->FramebufferTexture2D && b->BlitFramebuffer;
}

// Uploads BGRA pixels (top-down) to a GL texture and blits it to the
// default framebuffer with a vertical flip. Lazily creates the texture
// and FBO on first call. Reuses storage when dimensions don't change.
void BlitterDraw(GLBlitter* b, const uint8_t* pixels,
                  GLsizei w, GLsizei h, int fb_w, int fb_h) {
  if (b->texture == 0) {
    glGenTextures(1, &b->texture);
    glBindTexture(GL_TEXTURE_2D, b->texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    b->GenFramebuffers(1, &b->fbo);
    b->BindFramebuffer(GL_READ_FRAMEBUFFER, b->fbo);
    b->FramebufferTexture2D(GL_READ_FRAMEBUFFER, GL_COLOR_ATTACHMENT0,
                             GL_TEXTURE_2D, b->texture, 0);
    b->BindFramebuffer(GL_READ_FRAMEBUFFER, 0);
  }
  glBindTexture(GL_TEXTURE_2D, b->texture);
  if (w != b->tex_w || h != b->tex_h) {
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_BGRA,
                 GL_UNSIGNED_BYTE, pixels);
    b->tex_w = w;
    b->tex_h = h;
  } else {
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_BGRA,
                    GL_UNSIGNED_BYTE, pixels);
  }
  b->BindFramebuffer(GL_READ_FRAMEBUFFER, b->fbo);
  b->BindFramebuffer(GL_DRAW_FRAMEBUFFER, 0);
  // Source y0=h, y1=0 flips vertically (engine top-down, GL bottom-up).
  b->BlitFramebuffer(0, h, w, 0,
                     0, 0, fb_w, fb_h,
                     GL_COLOR_BUFFER_BIT, GL_LINEAR);
  b->BindFramebuffer(GL_READ_FRAMEBUFFER, 0);
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 5) {
    std::fprintf(stderr,
                 "usage: %s <engine_lib> <assets_dir> <icu_data> <port_file>\n",
                 argv[0]);
    return 64;
  }
  const std::string engine_lib_path = argv[1];
  const std::string assets_path = argv[2];
  const std::string icu_data_path = argv[3];
  const std::string port_file = argv[4];

#ifdef _WIN32
  WSADATA wsa = {};
  if (::WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
    std::fprintf(stderr, "WSAStartup failed\n");
    return 1;
  }
#endif

  // Load libflutter_engine.so dynamically. We resolve a single symbol --
  // FlutterEngineGetProcAddresses -- which fills out the table we use for
  // every other call. Means the embedder can be compiled without the
  // engine library present, and the user installs the engine separately
  // via flitR::install_engine().
  lib_handle_t engine_lib = lib_open(engine_lib_path.c_str());
  if (engine_lib == nullptr) {
    std::fprintf(stderr, "Failed to load engine library %s: %s\n",
                 engine_lib_path.c_str(), lib_error().c_str());
    return 1;
  }
  using GetProcsFn = FlutterEngineResult (*)(FlutterEngineProcTable*);
  auto get_procs = reinterpret_cast<GetProcsFn>(
      lib_sym(engine_lib, "FlutterEngineGetProcAddresses"));
  if (get_procs == nullptr) {
    std::fprintf(stderr,
                 "FlutterEngineGetProcAddresses not found in %s\n",
                 engine_lib_path.c_str());
    return 1;
  }
  g_engine.struct_size = sizeof(FlutterEngineProcTable);
  if (get_procs(&g_engine) != kSuccess || g_engine.Run == nullptr) {
    std::fprintf(stderr, "FlutterEngineGetProcAddresses failed\n");
    return 1;
  }

  glfwSetErrorCallback(OnGlfwError);
  if (!glfwInit()) {
    std::fprintf(stderr, "glfwInit failed\n");
    return 1;
  }

  glfwWindowHint(GLFW_VISIBLE, GLFW_TRUE);
  GLFWwindow* window = glfwCreateWindow(800, 600, "flitR", nullptr, nullptr);
  if (window == nullptr) {
    std::fprintf(stderr, "glfwCreateWindow failed\n");
    glfwTerminate();
    return 1;
  }
  glfwMakeContextCurrent(window);
  glfwSwapInterval(1);

  GLBlitter blitter;
  if (!BlitterInit(&blitter)) {
    std::fprintf(stderr, "Failed to load GL framebuffer functions\n");
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }

  WindowState ws;
  ws.window = window;
  ws.platform_thread_id = std::this_thread::get_id();
  glfwSetWindowUserPointer(window, &ws);
  glfwSetFramebufferSizeCallback(window, OnFramebufferSize);
  glfwSetMouseButtonCallback(window, OnMouseButton);
  glfwSetCursorPosCallback(window, OnCursorPos);
  glfwSetKeyCallback(window, OnKey);
  glfwSetCharCallback(window, OnChar);
  glfwSetScrollCallback(window, OnScroll);
  glfwSetWindowCloseCallback(window, OnWindowClose);
  glfwFocusWindow(window);

  FlutterRendererConfig renderer = {};
  renderer.type = kSoftware;
  renderer.software.struct_size = sizeof(FlutterSoftwareRendererConfig);
  renderer.software.surface_present_callback = SoftwareSurfacePresent;

  FlutterTaskRunnerDescription platform_runner = {};
  platform_runner.struct_size = sizeof(FlutterTaskRunnerDescription);
  platform_runner.user_data = &ws;
  platform_runner.runs_task_on_current_thread_callback =
      RunsTaskOnPlatformThread;
  platform_runner.post_task_callback = PostPlatformTask;
  platform_runner.identifier = 1;
  FlutterCustomTaskRunners task_runners = {};
  task_runners.struct_size = sizeof(FlutterCustomTaskRunners);
  task_runners.platform_task_runner = &platform_runner;

  FlutterProjectArgs args = {};
  args.struct_size = sizeof(FlutterProjectArgs);
  args.assets_path = assets_path.c_str();
  args.icu_data_path = icu_data_path.c_str();
  args.platform_message_callback = OnPlatformMessage;
  args.custom_task_runners = &task_runners;

  FlutterEngineResult result = g_engine.Run(FLUTTER_ENGINE_VERSION,
                                              &renderer, &args, &ws,
                                              &ws.engine);
  if (result != kSuccess || ws.engine == nullptr) {
    std::fprintf(stderr, "FlutterEngineRun failed: %d\n", result);
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }
  SendWindowMetrics(&ws);

  int port = 0;
  socket_t listen_fd = OpenListener(&port);
  if (listen_fd == INVALID_SOCKET) {
    std::fprintf(stderr, "Failed to open listener: %s\n", std::strerror(errno));
    g_engine.Shutdown(ws.engine);
    glfwDestroyWindow(window);
    glfwTerminate();
    return 1;
  }
  {
    std::ofstream pf(port_file);
    pf << port << "\n";
  }

  std::atomic<bool> stop{false};
  std::thread listener(ListenLoop, listen_fd, &ws, &stop);

  while (!glfwWindowShouldClose(window) &&
         !ws.client_gone.load(std::memory_order_relaxed)) {
    glfwWaitEventsTimeout(0.016);
    DrainPlatformTasks(&ws);

    // Forward the latest pending scene to the engine on the platform
    // (main) thread. Re-send periodically until the first frame for that
    // scene comes back; afterwards only on new scenes.
    bool send_now = false;
    std::vector<uint8_t> to_send;
    {
      std::lock_guard<std::mutex> lock(ws.mu);
      const auto now = std::chrono::steady_clock::now();
      if (!ws.pending_scene.empty()) {
        const bool retry_window =
            !ws.first_frame_seen &&
            now - ws.last_send >= std::chrono::milliseconds(50);
        if (ws.scene_dirty || retry_window) {
          to_send = ws.pending_scene;
          ws.scene_dirty = false;
          ws.last_send = now;
          send_now = true;
        }
      }
    }
    if (send_now) {
      // Resize the window to the scene's canvas when it changes. On the main
      // thread; the framebuffer callback re-sends window metrics to the engine.
      SceneSize ss = SniffSceneSize(to_send);
      if (ss.width > 0 && ss.height > 0 &&
          (static_cast<int>(ss.width) != ws.applied_w ||
           static_cast<int>(ss.height) != ws.applied_h)) {
        glfwSetWindowSize(window, static_cast<int>(ss.width),
                          static_cast<int>(ss.height));
        ws.applied_w = static_cast<int>(ss.width);
        ws.applied_h = static_cast<int>(ss.height);
      }
      FlutterPlatformMessage msg = {};
      msg.struct_size = sizeof(FlutterPlatformMessage);
      msg.channel = "flitR/scene";
      msg.message = to_send.data();
      msg.message_size = to_send.size();
      g_engine.SendPlatformMessage(ws.engine, &msg);
    }

    int fb_w = 0;
    int fb_h = 0;
    glfwGetFramebufferSize(window, &fb_w, &fb_h);
    glViewport(0, 0, fb_w, fb_h);

    std::vector<uint8_t> pixels;
    size_t pw = 0;
    size_t ph = 0;
    {
      std::lock_guard<std::mutex> lock(ws.mu);
      if (ws.dirty) {
        pixels = std::move(ws.staging);
        ws.staging.clear();
        pw = ws.width;
        ph = ws.height;
        ws.dirty = false;
      } else {
        // No new frame; nothing to redraw. Skip swap to avoid burning vsync.
        continue;
      }
    }

    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    BlitterDraw(&blitter, pixels.data(),
                static_cast<GLsizei>(pw), static_cast<GLsizei>(ph),
                fb_w, fb_h);
    glfwSwapBuffers(window);
  }

  stop.store(true, std::memory_order_relaxed);
  ::shutdown(listen_fd, SHUT_RDWR);
  closesocket(listen_fd);
  if (listener.joinable()) listener.join();
  ::unlink(port_file.c_str());

  g_engine.Shutdown(ws.engine);
  lib_close(engine_lib);
  glfwDestroyWindow(window);
  glfwTerminate();
#ifdef _WIN32
  ::WSACleanup();
#endif
  return 0;
}
