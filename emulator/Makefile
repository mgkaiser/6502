CXX ?= c++
CXXFLAGS ?= -O3
CXXFLAGS += -std=c++17 -Wall -Wextra -Wpedantic
BUILD ?= ../build/emulator
SDL_CFLAGS ?= $(shell pkg-config --cflags sdl2 2>/dev/null)
SDL_LIBS ?= $(shell pkg-config --libs sdl2 2>/dev/null)
CORE = cpu.cpp machine.cpp geometry.cpp sd.cpp
HEADERS = cpu.hpp machine.hpp sd.hpp frontend.hpp status.hpp ../common/sd_image.hpp
.PHONY: all headless sdl test clean
all: $(BUILD)/mgk1-emu $(BUILD)/mgk1-emu-headless $(BUILD)/mgk1-emu-sdl
$(BUILD):
	mkdir -p $@
# Default executable is interactive, not the old silent headless launcher.
$(BUILD)/mgk1-emu: $(CORE) main.cpp sdl.cpp $(HEADERS) | $(BUILD)
	@test -n "$(SDL_LIBS)" || { echo "Install SDL2 headers and library (sudo apt install libsdl2-dev), or make headless."; exit 1; }
	$(CXX) $(CXXFLAGS) $(SDL_CFLAGS) $(CORE) main.cpp sdl.cpp $(SDL_LIBS) -o $@
$(BUILD)/mgk1-emu-sdl: $(BUILD)/mgk1-emu
	ln -sfn mgk1-emu $@
sdl: $(BUILD)/mgk1-emu $(BUILD)/mgk1-emu-sdl
$(BUILD)/mgk1-emu-headless: $(CORE) main.cpp $(HEADERS) | $(BUILD)
	$(CXX) $(CXXFLAGS) -DMGK_HEADLESS_ONLY $(CORE) main.cpp -o $@
headless: $(BUILD)/mgk1-emu-headless
$(BUILD)/tests: $(CORE) tests.cpp $(HEADERS) ../native/sd_backing.hpp | $(BUILD)
	$(CXX) $(CXXFLAGS) $(CORE) tests.cpp -o $@
test: $(BUILD)/tests
	$(BUILD)/tests
clean:
	rm -f $(BUILD)/mgk1-emu $(BUILD)/mgk1-emu-sdl $(BUILD)/mgk1-emu-headless $(BUILD)/tests
