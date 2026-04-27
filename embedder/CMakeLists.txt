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

add_executable(flitR_spike main.cpp)
target_include_directories(flitR_spike PRIVATE ${ENGINE_DIR})
target_link_libraries(flitR_spike PRIVATE
  ${ENGINE_DIR}/libflutter_engine.so
  pthread
  dl
)

# Engine .so lives next to the binary at runtime; rpath '$ORIGIN' resolves it
# without needing LD_LIBRARY_PATH, after we copy it into the build dir.
set_target_properties(flitR_spike PROPERTIES
  BUILD_RPATH "\$ORIGIN"
  INSTALL_RPATH "\$ORIGIN"
)

add_custom_command(TARGET flitR_spike POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
    ${ENGINE_DIR}/libflutter_engine.so
    $<TARGET_FILE_DIR:flitR_spike>/libflutter_engine.so
)
