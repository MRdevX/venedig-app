HOUSE_RULES ?= $(HOME)/Develop/Github/house-rules
DERIVED := .build/xcode

.PHONY: gate build test app install house-rules-sync house-rules-check

gate: house-rules-check build test app

build:
	swift build

test:
	swift test

app:
	cd App && xcodegen generate
	xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Debug -derivedDataPath $(DERIVED) build -quiet
	xcodebuild -project App/Venedig.xcodeproj -scheme "Venedig iOS" -destination 'generic/platform=iOS Simulator' -configuration Debug -derivedDataPath $(DERIVED) build -quiet

install:
	cd App && xcodegen generate
	xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Release -derivedDataPath $(DERIVED) build -quiet
	osascript -e 'quit app id "com.targela.Venedig"'
	rm -rf /Applications/Venedig.app
	ditto $(DERIVED)/Build/Products/Release/Venedig.app /Applications/Venedig.app
	open /Applications/Venedig.app

house-rules-sync:
	node $(HOUSE_RULES)/bin/house-rules.mjs sync --project=.

house-rules-check:
	python3 scripts/house-rules-check.py
