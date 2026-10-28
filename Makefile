SHELL := /bin/bash
.DEFAULT_GOAL := run

PACKAGE := Packages/KelpieKit
BREW_TOOLS := xcodegen xcbeautify swiftlint swiftformat
DERIVED := build/DerivedData
APP := $(DERIVED)/Build/Products/Debug/Kelpie.app
XCODEBUILD := xcodebuild -project Kelpie.xcodeproj -scheme Kelpie -configuration Debug \
	-derivedDataPath $(DERIVED) -destination 'platform=macOS,arch=arm64'

.PHONY: bootstrap test cli generate build run stop smoke lint format check clean

bootstrap:
	@xcodebuild -version | grep -q '^Xcode 27' || { echo "Kelpie needs Xcode 27, select it with xcode-select" >&2; exit 1; }
	@xcodebuild -checkFirstLaunchStatus || { echo "Xcode setup is incomplete, run: sudo xcodebuild -runFirstLaunch" >&2; exit 1; }
	brew install --quiet $(BREW_TOOLS)

test:
	swift test --package-path $(PACKAGE)

cli:
	swift build --package-path $(PACKAGE) --product kelpie

generate:
	xcodegen generate --use-cache --quiet

build: generate
	set -o pipefail; $(XCODEBUILD) build | xcbeautify --quiet

run: build cli
	scripts/run.sh $(APP)

stop:
	scripts/stop.sh $(APP)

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
	rm -rf build Kelpie.xcodeproj $(PACKAGE)/.build
