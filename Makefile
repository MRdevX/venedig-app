HOUSE_RULES ?= $(HOME)/Develop/Github/house-rules
DERIVED := .build/xcode
# xcbeautify shortens xcodebuild output (errors and warnings only); plain output where it is not installed.
XCB := $(if $(shell command -v xcbeautify),| xcbeautify --quiet,)
SHELL := /bin/bash
.SHELLFLAGS := -o pipefail -c

.PHONY: gate build test app install lint format house-rules-sync house-rules-check

gate: house-rules-check build test app

build:
	swift build

test:
	swift test

app:
	cd App && xcodegen generate
	xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Debug -derivedDataPath $(DERIVED) build -quiet $(XCB)
	xcodebuild -project App/Venedig.xcodeproj -scheme "Venedig iOS" -destination 'generic/platform=iOS Simulator' -configuration Debug -derivedDataPath $(DERIVED) build -quiet $(XCB)

install:
	cd App && xcodegen generate
	xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Release -derivedDataPath $(DERIVED) build -quiet $(XCB)
	osascript -e 'quit app id "com.targela.Venedig"'
	rm -rf /Applications/Venedig.app
	ditto $(DERIVED)/Build/Products/Release/Venedig.app /Applications/Venedig.app
	open /Applications/Venedig.app

# Not part of the gate yet: the codebase has no lint baseline.
lint:
	swiftformat Sources Tests App --lint --quiet
	swiftlint lint --quiet Sources Tests App

format:
	swiftformat Sources Tests App

house-rules-sync:
	node $(HOUSE_RULES)/bin/house-rules.mjs sync --project=.

house-rules-check:
	python3 scripts/house-rules-check.py
