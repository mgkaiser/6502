CXX ?= c++
CXXFLAGS ?= -O3
CXXFLAGS += -std=c++17 -Wall -Wextra -Wpedantic
BUILD ?= ../build/emulator
CORE = cpu.cpp machine.cpp
.PHONY: all test clean
all: $(BUILD)/mgk1-emu
$(BUILD):
	mkdir -p $@
$(BUILD)/mgk1-emu: $(CORE) main.cpp cpu.hpp machine.hpp | $(BUILD)
	$(CXX) $(CXXFLAGS) $(CORE) main.cpp -o $@
$(BUILD)/tests: $(CORE) tests.cpp cpu.hpp machine.hpp | $(BUILD)
	$(CXX) $(CXXFLAGS) $(CORE) tests.cpp -o $@
test: $(BUILD)/tests
	$(BUILD)/tests
clean:
	rm -f $(BUILD)/mgk1-emu $(BUILD)/mgk1-emu-sdl $(BUILD)/tests

# SDL is optional; headless build needs only a C++17 compiler and make.
.PHONY: sdl
sdl: $(BUILD)/mgk1-emu-sdl
$(BUILD)/mgk1-emu-sdl: $(CORE) sdl.cpp cpu.hpp machine.hpp | $(BUILD)
	pkg-config --exists sdl2 || { echo "Install SDL2 development headers (libsdl2-dev on Ubuntu)."; exit 1; }
	$(CXX) $(CXXFLAGS) $(CORE) sdl.cpp $$(pkg-config --cflags --libs sdl2) -o $@
