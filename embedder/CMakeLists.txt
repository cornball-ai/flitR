cmake_minimum_required(VERSION 3.16)
project(flitR_embedder CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Headers only -- we resolve engine symbols via dlopen at runtime, not at
# link time. CRAN nodes can't be expected to ship a precompiled engine
# library; install_engine() drops one into R_user_dir at first use.
set(ENGINE_DIR ${CMAKE_SOURCE_DIR}/../third_party/flutter_engine)

if(NOT EXISTS ${ENGINE_DIR}/flutter_embedder.h)
  message(FATAL_ERROR
    "flutter_embedder.h missing. Run tools/fetch_engine.sh first.")
endif()

# --- offline render-to-PNG spike ---------------------------------------------

add_executable(flitR_spike main.cpp)
target_include_directories(flitR_spike PRIVATE ${ENGINE_DIR})
target_link_libraries(flitR_spike PRIVATE
  ${ENGINE_DIR}/libflutter_engine.so
  pthread
  dl
)
set_target_properties(flitR_spike PROPERTIES
  BUILD_RPATH "\$ORIGIN"
  INSTALL_RPATH "\$ORIGIN"
)
add_custom_command(TARGET flitR_spike POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
    ${ENGINE_DIR}/libflutter_engine.so
    $<TARGET_FILE_DIR:flitR_spike>/libflutter_engine.so
)

# --- windowed embedder (CRAN-track build) ------------------------------------

include(FetchContent)
set(GLFW_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_DOCS OFF CACHE BOOL "" FORCE)
set(GLFW_INSTALL OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_WAYLAND OFF CACHE BOOL "" FORCE)
set(GLFW_BUILD_X11 ON CACHE BOOL "" FORCE)
FetchContent_Declare(glfw
  GIT_REPOSITORY https://github.com/glfw/glfw.git
  GIT_TAG 3.4
  GIT_SHALLOW TRUE
)
FetchContent_MakeAvailable(glfw)

set(OpenGL_GL_PREFERENCE LEGACY)
find_package(OpenGL REQUIRED)
find_package(X11 REQUIRED)

add_executable(flitR_window window.cpp)
target_include_directories(flitR_window PRIVATE ${ENGINE_DIR})
# No engine library at link time. dlopen pulls it in at runtime, address
# supplied via argv from R-side engine_paths().
target_link_libraries(flitR_window PRIVATE
  glfw
  OpenGL::GL
  X11::X11
  pthread
  dl
)
