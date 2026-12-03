SHELL := /bin/bash
.DEFAULT_GOAL := run

PACKAGE := Packages/KelpieKit
BREW_TOOLS := xcodegen xcbeautify swiftlint swiftformat
DERIVED := build/DerivedData
APP := $(DERIVED)/Build/Products/Debug/Kelpie.app
# Tree-sitter reparses on every keystroke, and its C code at -O0 takes 300 ms for a 500 KB file.
OPTIMIZE_C := -Xcc -O2
-include local.mk
KELPIE_SIGN_IDENTITY ?= -
# A self-signed identity has no Team ID, so the hardened runtime refuses a separate debug dylib.
SIGN := KELPIE_SIGN_IDENTITY='$(KELPIE_SIGN_IDENTITY)' ENABLE_DEBUG_DYLIB=NO
XCODEBUILD := xcodebuild -project Kelpie.xcodeproj -scheme Kelpie -configuration Debug GCC_OPTIMIZATION_LEVEL=2 $(SIGN) \
	-derivedDataPath $(DERIVED) -destination 'platform=macOS,arch=arm64'
# Its own folder, so a release build never replaces the files of the running debug app.
RELEASE := build/Release
RELEASE_APP := $(RELEASE)/Build/Products/Release/Kelpie.app
INSTALLED := /Applications/Kelpie.app

.PHONY: bootstrap ghostty test cli generate build run stop release install smoke lint format check clean

bootstrap:
	@xcodebuild -version | grep -q '^Xcode 27' || { echo "Kelpie needs Xcode 27, select it with xcode-select" >&2; exit 1; }
	@xcodebuild -checkFirstLaunchStatus || { echo "Xcode setup is incomplete, run: sudo xcodebuild -runFirstLaunch" >&2; exit 1; }
	brew install --quiet $(BREW_TOOLS)
	@xcrun -sdk macosx metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
	$(MAKE) ghostty

ghostty:
	scripts/ghostty.sh

test:
	@scripts/ghostty.sh --check
	GHOSTTY_RESOURCES_DIR="$(CURDIR)/build/ghostty/resources/ghostty" swift test --package-path $(PACKAGE) $(OPTIMIZE_C) $(if $(FILTER),--filter '$(FILTER)')

cli:
	@scripts/ghostty.sh --check
	swift build --package-path $(PACKAGE) --product kelpie

generate:
	@scripts/ghostty.sh --check
	xcodegen generate --use-cache --quiet

build: generate
	set -o pipefail; $(XCODEBUILD) build | xcbeautify --quiet

run: build cli
	scripts/run.sh $(APP)

stop:
	scripts/stop.sh $(APP)

release: generate
	set -o pipefail; xcodebuild -project Kelpie.xcodeproj -scheme Kelpie -configuration Release ARCHS=arm64 $(SIGN) \
		$(if $(VERSION),MARKETING_VERSION=$(VERSION)) $(if $(BUILD_NUMBER),CURRENT_PROJECT_VERSION=$(BUILD_NUMBER)) \
		$(if $(UPDATE_REPOSITORY),KELPIE_UPDATE_REPOSITORY=$(UPDATE_REPOSITORY)) \
		-derivedDataPath $(RELEASE) -clonedSourcePackagesDirPath $(DERIVED)/SourcePackages \
		-destination 'platform=macOS,arch=arm64' build | xcbeautify --quiet

install: release
	rsync -a --delete $(RELEASE_APP)/ $(INSTALLED)/

smoke:
	scripts/smoke.sh

lint:
	swiftformat --lint --quiet .
	swiftlint lint --quiet --strict

format:
	swiftformat --quiet .

check:
	$(MAKE) test
	$(MAKE) lint
	$(MAKE) smoke

clean: stop
	scripts/end-sessions.sh
	rm -rf build Kelpie.xcodeproj $(PACKAGE)/.build
