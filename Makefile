.PHONY: build run install icon debug test self-test switch-test clean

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

# Unit tests for the window order; no permissions needed.
# The compiler does not always find the Swift Testing macro plugin by itself
# when only the Command Line Tools are installed, so its path is passed along.
TESTING_PLUGINS = $(dir $(shell xcrun --find swift))../lib/swift/host/plugins/testing
test:
	swift test -Xswiftc -plugin-path -Xswiftc "$(TESTING_PLUGINS)"

# Headless diagnostics: writes ~/Library/Logs/NeoHyperSwitch/self-test.log
self-test: build
	open -n -W "dist/NeoHyperSwitch.app" --args --self-test
	cat ~/Library/Logs/NeoHyperSwitch/self-test.log

# Switches between your two most recent windows a few times and checks the
# result. Do not touch the keyboard while it runs (about 6 seconds).
switch-test: build
	open -n -W "dist/NeoHyperSwitch.app" --args --switch-test
	cat ~/Library/Logs/NeoHyperSwitch/switch-test.log

clean:
	rm -rf .build .build-codex dist
