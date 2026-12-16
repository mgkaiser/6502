cmake_minimum_required(VERSION 3.16)
project(mgk1_native LANGUAGES CXX)
find_package(verilator REQUIRED HINTS $ENV{VERILATOR_ROOT})
set(MGK1_THREADS 1 CACHE STRING "Verilator model threads")
get_filename_component(RTL "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
add_executable(mgk1 main.cpp)
target_compile_features(mgk1 PRIVATE cxx_std_17)
verilate(mgk1 SOURCES "${RTL}/6502_simulator.v"
  TOP_MODULE top PREFIX Vtop INCLUDE_DIRS "${RTL}"
  VERILATOR_ARGS -Wno-fatal --threads ${MGK1_THREADS})
enable_testing()
add_test(NAME native_smoke COMMAND mgk1 --cycles 1000000)
set_tests_properties(native_smoke PROPERTIES WORKING_DIRECTORY "${RTL}")

find_package(SDL2 QUIET)
if(SDL2_FOUND)
  add_executable(mgk1-sdl sdl.cpp)
  target_compile_features(mgk1-sdl PRIVATE cxx_std_17)
  if(TARGET SDL2::SDL2)
    target_link_libraries(mgk1-sdl PRIVATE SDL2::SDL2)
  else()
    target_include_directories(mgk1-sdl PRIVATE ${SDL2_INCLUDE_DIRS})
    target_link_libraries(mgk1-sdl PRIVATE ${SDL2_LIBRARIES})
  endif()
  verilate(mgk1-sdl SOURCES "${RTL}/6502_simulator.v"
    TOP_MODULE top PREFIX Vtop INCLUDE_DIRS "${RTL}"
    VERILATOR_ARGS -Wno-fatal --threads ${MGK1_THREADS})
endif()
