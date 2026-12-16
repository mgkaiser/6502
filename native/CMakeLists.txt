cmake_minimum_required(VERSION 3.16)
project(mgk1_native LANGUAGES CXX)
find_package(verilator REQUIRED HINTS $ENV{VERILATOR_ROOT})
get_filename_component(RTL "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
add_executable(mgk1 main.cpp)
target_compile_features(mgk1 PRIVATE cxx_std_17)
verilate(mgk1 SOURCES "${RTL}/6502_simulator.v"
  TOP_MODULE top PREFIX Vtop INCLUDE_DIRS "${RTL}"
  VERILATOR_ARGS -Wno-fatal)
enable_testing()
add_test(NAME native_smoke COMMAND mgk1 --cycles 1000000)
set_tests_properties(native_smoke PROPERTIES WORKING_DIRECTORY "${RTL}")
