cmake_minimum_required(VERSION 3.16)
project(mgk1_native LANGUAGES CXX)
# Honor Homebrew's VERILATOR_ROOT on modern CMake while retaining 3.16 support.
if(POLICY CMP0144)
  cmake_policy(SET CMP0144 NEW)
endif()
find_package(verilator REQUIRED HINTS $ENV{VERILATOR_ROOT})
set(MGK1_THREADS 1 CACHE STRING "Verilator model threads")
set(MGK1_VERILATOR_OPT "" CACHE STRING "Additional Verilator optimization flags")
option(MGK1_GEOMETRY "Enable geometry accelerator" ON)
option(MGK1_GDC "Enable graphics drawing accelerator" ON)
option(MGK1_GDC_POLYGON "Enable GDC polygon rasterizer" ON)
option(MGK1_SPRITES "Enable sprite renderer" ON)
option(MGK1_BULK "Enable bulk geometry" ON)
option(MGK1_POLYGON "Enable polygon geometry" ON)
option(MGK1_VIEWPORT "Enable viewport clipping" ON)
option(MGK1_OBJECT "Enable object transformation" ON)
option(MGK1_VIEWPORT_EDGE "Enable viewport edge clipper" ON)
option(MGK1_DIAGNOSTICS "Enable internal diagnostic instrumentation" ON)
set(MGK1_DEFINES "")
if(NOT MGK1_DIAGNOSTICS)
  list(APPEND MGK1_DEFINES "+define+MGK1_NO_DIAGNOSTICS")
  add_compile_definitions(MGK1_NO_DIAGNOSTICS)
endif()
foreach(unit GEOMETRY GDC GDC_POLYGON SPRITES BULK POLYGON VIEWPORT OBJECT VIEWPORT_EDGE)
  if(NOT MGK1_${unit})
    list(APPEND MGK1_DEFINES "+define+MGK1_NO_${unit}")
  endif()
endforeach()
get_filename_component(RTL "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
add_executable(mgk1 main.cpp)
target_compile_features(mgk1 PRIVATE cxx_std_17)
verilate(mgk1 SOURCES "${RTL}/6502_simulator.v"
  TOP_MODULE top PREFIX Vtop INCLUDE_DIRS "${RTL}"
  VERILATOR_ARGS -Wno-fatal --threads ${MGK1_THREADS} ${MGK1_DEFINES} ${MGK1_VERILATOR_OPT})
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
    VERILATOR_ARGS -Wno-fatal --threads ${MGK1_THREADS} ${MGK1_DEFINES} ${MGK1_VERILATOR_OPT})
endif()

option(MGK1_DIFFERENTIAL "Build headless cross-engine regression" OFF)
if(MGK1_DIFFERENTIAL)
  add_executable(mgk1-differential differential.cpp
    ../emulator/cpu.cpp ../emulator/machine.cpp ../emulator/geometry.cpp ../emulator/sd.cpp)
  target_compile_features(mgk1-differential PRIVATE cxx_std_17)
  verilate(mgk1-differential SOURCES "${RTL}/6502_simulator.v"
    TOP_MODULE top PREFIX Vtop INCLUDE_DIRS "${RTL}"
    VERILATOR_ARGS -Wno-fatal --threads 1 --public-flat-rw)
  add_test(NAME cross_engine COMMAND mgk1-differential)
  set_tests_properties(cross_engine PROPERTIES WORKING_DIRECTORY "${RTL}")
endif()

# Separate model: the native reference remains independently qualified.
# No diagnostic feature-disable flags: the physical top uses its defaults.
option(MGK1_FPGA_DIFFERENTIAL "Build board-facing firmware/SPI regression" OFF)
if(MGK1_FPGA_DIFFERENTIAL)
  add_executable(mgk1-fpga-differential differential.cpp
    ../emulator/cpu.cpp ../emulator/machine.cpp ../emulator/geometry.cpp ../emulator/sd.cpp)
  target_compile_features(mgk1-fpga-differential PRIVATE cxx_std_17)
  target_compile_definitions(mgk1-fpga-differential PRIVATE MGK1_DIFF_FPGA)
  verilate(mgk1-fpga-differential SOURCES "${CMAKE_CURRENT_SOURCE_DIR}/fpga_fixture.v"
    TOP_MODULE mgk_fpga_fixture PREFIX Vmgk_fpga_fixture INCLUDE_DIRS "${RTL}"
    VERILATOR_ARGS -Wno-fatal --threads 1)
  add_test(NAME fpga_boot_spi COMMAND mgk1-fpga-differential --boot-only)
  set_tests_properties(fpga_boot_spi PROPERTIES WORKING_DIRECTORY "${RTL}")
  add_test(NAME fpga_firmware_differential COMMAND mgk1-fpga-differential)
  set_tests_properties(fpga_firmware_differential PROPERTIES WORKING_DIRECTORY "${RTL}")
endif()
