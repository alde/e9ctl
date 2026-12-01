# With only the Command Line Tools installed (no Xcode), xcrun cannot report a
# platform path, so SwiftPM guesses wrong and cannot find Swift Testing's module
# or its macro plugin. Point it at the real locations. With Xcode selected these
# flags are unnecessary and left out.
DEVELOPER_DIR := $(shell xcode-select -p)
ifeq ($(DEVELOPER_DIR),/Library/Developer/CommandLineTools)
TESTING_FRAMEWORKS := $(DEVELOPER_DIR)/Library/Developer/Frameworks
TEST_FLAGS := --build-system native \
	-Xswiftc -F -Xswiftc $(TESTING_FRAMEWORKS) \
	-Xswiftc -plugin-path -Xswiftc $(DEVELOPER_DIR)/usr/lib/swift/host/plugins/testing \
	-Xlinker -rpath -Xlinker $(TESTING_FRAMEWORKS) \
	-Xlinker -rpath -Xlinker $(DEVELOPER_DIR)/Library/Developer/usr/lib
endif

# ~/.local/bin is user-writable and conventionally on PATH, so no sudo is needed.
PREFIX ?= $(HOME)/.local

.PHONY: build test release install

build:
	swift build

test:
	swift test $(TEST_FLAGS)

release:
	swift build -c release

install: release
	install -d $(PREFIX)/bin
	install -m 755 .build/release/e9ctl $(PREFIX)/bin/e9ctl
