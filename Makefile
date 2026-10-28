SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := test

PACKAGE := Packages/KelpieKit
BREW_TOOLS := xcodegen xcbeautify swiftlint swiftformat

.PHONY: bootstrap test cli

bootstrap:
	@xcodebuild -version | grep -q '^Xcode 27' || { echo "Kelpie needs Xcode 27, select it with xcode-select" >&2; exit 1; }
	brew install --quiet $(BREW_TOOLS)

test:
	swift test --package-path $(PACKAGE)

cli:
	swift build --package-path $(PACKAGE) --product kelpie
