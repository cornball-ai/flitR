cmake_minimum_required(VERSION 3.16)
project(flitR_embedder CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# flutter_embedder.h lives in the source tree (vendored, BSD-3
# licensed). Engine symbols resolve via dlopen at runtime, not link
# time, so the build needs only the header.
set(EMBEDDER_HEADER_DIR ${CMAKE_SOURCE_DIR})
if(NOT EXISTS ${EMBEDDER_HEADER_DIR}/flutter_embedder.h)
  message(FATAL_ERROR "flutter_embedder.h missing from embedder/")
endif()

# Optional: build the offline render-to-PNG spike (flitR_spike). Off by
# default for the CRAN-track build because it links libflutter_engine.so
# directly, which we don't ship. Enable in dev with -DFLITR_BUILD_SPIKE=ON.
option(FLITR_BUILD_SPIKE "Build the offline render-to-PNG spike binary"
       OFF)

# --- windowed embedder (the CRAN-track build target) ------------------------

# GLFW is vendored at embedder/glfw/ (zlib/libpng license, see
# embedder/glfw/LICENSE.md). add_subdirectory() handles the per-platform
# build internally -- X11 on Linux, Cocoa on macOS, Win32 on Windows.
# Vendoring instead of FetchContent because CRAN nodes don't allow
# network access during configure.
set(GLFW_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_DOCS OFF CACHE BOOL "" FORCE)
set(GLFW_INSTALL OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_WAYLAND OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_X11 ON CACHE BOOL "" FORCE)
add_subdirectory(${CMAKE_SOURCE_DIR}/glfw EXCLUDE_FROM_ALL)

set(OpenGL_GL_PREFERENCE LEGACY)
find_package(OpenGL REQUIRED)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  find_package(X11 REQUIRED)
endif()

add_executable(flitR_window window.cpp)
target_include_directories(flitR_window PRIVATE ${EMBEDDER_HEADER_DIR})
# No engine library at link time. dlopen pulls it in at runtime, address
# supplied via argv from R-side engine_paths().
target_link_libraries(flitR_window PRIVATE
  glfw
  OpenGL::GL
  pthread
  ${CMAKE_DL_LIBS}
)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  target_link_libraries(flitR_window PRIVATE X11::X11)
endif()

# --- offline spike (dev only) ----------------------------------------------

if(FLITR_BUILD_SPIKE)
  set(SPIKE_ENGINE_DIR
      ${CMAKE_SOURCE_DIR}/../third_party/flutter_engine
      CACHE PATH "Path to the prebuilt engine (Linux dev only)")
  if(NOT EXISTS ${SPIKE_ENGINE_DIR}/libflutter_engine.so)
    message(WARNING
      "FLITR_BUILD_SPIKE=ON but ${SPIKE_ENGINE_DIR}/libflutter_engine.so "
      "is missing; skipping flitR_spike.")
  else()
    add_executable(flitR_spike main.cpp)
    target_include_directories(flitR_spike PRIVATE ${EMBEDDER_HEADER_DIR})
    target_link_libraries(flitR_spike PRIVATE
      ${SPIKE_ENGINE_DIR}/libflutter_engine.so
      pthread
      dl
    )
    set_target_properties(flitR_spike PROPERTIES
      BUILD_RPATH "\$ORIGIN"
      INSTALL_RPATH "\$ORIGIN"
    )
    add_custom_command(TARGET flitR_spike POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E copy_if_different
        ${SPIKE_ENGINE_DIR}/libflutter_engine.so
        $<TARGET_FILE_DIR:flitR_spike>/libflutter_engine.so
    )
  endif()
endif()
