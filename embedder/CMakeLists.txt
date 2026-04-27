cmake_minimum_required(VERSION 3.16)
project(flitR_embedder_spike CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(ENGINE_DIR ${CMAKE_SOURCE_DIR}/../third_party/flutter_engine)

if(NOT EXISTS ${ENGINE_DIR}/libflutter_engine.so)
  message(FATAL_ERROR
    "Flutter Engine artifact missing. Run tools/fetch_engine.sh first.")
endif()

# --- common: software-only spike ---------------------------------------------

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

# --- windowed embedder -------------------------------------------------------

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
target_link_libraries(flitR_window PRIVATE
  ${ENGINE_DIR}/libflutter_engine.so
  glfw
  OpenGL::GL
  X11::X11
  pthread
  dl
)
set_target_properties(flitR_window PROPERTIES
  BUILD_RPATH "\$ORIGIN"
  INSTALL_RPATH "\$ORIGIN"
)
add_custom_command(TARGET flitR_window POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
    ${ENGINE_DIR}/libflutter_engine.so
    $<TARGET_FILE_DIR:flitR_window>/libflutter_engine.so
)
