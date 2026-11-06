.PHONY: build run clean debug

build:
	./build.sh

run: build
	open "dist/NeoHyperSwitch.app"

debug:
	swift build

clean:
	rm -rf .build dist
