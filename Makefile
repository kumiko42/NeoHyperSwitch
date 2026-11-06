.PHONY: build run install icon debug test clean

build:
	./build.sh

run: build
	open "dist/NeoHyperSwitch.app"

# Replace /Applications/NeoHyperSwitch.app in place and relaunch it.
# Permissions are kept because every build is signed with the same identity.
install:
	./build.sh --install

icon:
	swift Scripts/make-icon.swift

debug:
	swift build

# Headless diagnostics: writes ~/Library/Logs/NeoHyperSwitch/self-test.log
test: build
	open -n -W "dist/NeoHyperSwitch.app" --args --self-test
	cat ~/Library/Logs/NeoHyperSwitch/self-test.log

clean:
	rm -rf .build .build-codex dist
