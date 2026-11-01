HOUSE_RULES ?= $(HOME)/Develop/Github/house-rules
DERIVED := .build/xcode

.PHONY: gate build test app house-rules-sync house-rules-check

gate: house-rules-check build test app

build:
	swift build

test:
	swift test

app:
	cd App && xcodegen generate
	xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Debug -derivedDataPath $(DERIVED) build -quiet
	xcodebuild -project App/Venedig.xcodeproj -scheme "Venedig iOS" -destination 'generic/platform=iOS Simulator' -configuration Debug -derivedDataPath $(DERIVED) build -quiet

house-rules-sync:
	node $(HOUSE_RULES)/bin/house-rules.mjs sync --project=.

house-rules-check:
	python3 scripts/house-rules-check.py
