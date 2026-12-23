# Drawerly ("收哪裡") — iPhone/iPad app that records what is stored in each cabinet and drawer.
#
#   make test     unit and navigation tests on the simulator
#   make run      build, install and launch on the simulator
#   make check    everything that gates a release; run before push or tag
#
# Drawerly.xcodeproj is generated from project.yml via xcodegen — not hand-edited and
# not committed. Edit project.yml, then `make generate`.

SHELL     := /bin/bash
PROJECT   := Drawerly.xcodeproj
SCHEME    := Drawerly
DERIVED   := build
BUNDLE_ID := com.zeyanlin.drawerly
TEAM_ID   := NKJSLB6HBR
SIMULATOR ?= Drawerly iPhone 17
SIM_TYPE  ?= iPhone 17
SIM_OS    ?= 27.0
DESTINATION := platform=iOS Simulator,name=$(SIMULATOR),OS=$(SIM_OS)
ARCHIVE   := $(DERIVED)/$(SCHEME).xcarchive
EXPORT    := $(DERIVED)/export
SWIFT_SOURCES := Drawerly DrawerlyTests DrawerlyUITests

.DEFAULT_GOAL := help
.PHONY: help setup generate icon screenshots simulator build test l10n run lint fmt check release archive ipa upload open clean

help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

setup: ## Install tools (xcodegen via mise) and the pre-push hook
	mise use -g xcodegen
	git config core.hooksPath .githooks

generate: ## Regenerate Drawerly.xcodeproj from project.yml
	xcodegen generate --quiet

icon: ## Render the app icon from design/icon.svg (needs rsvg-convert, magick)
	rsvg-convert -w 1024 -h 1024 design/icon.svg -o $(DERIVED)/icon-raw.png
	magick $(DERIVED)/icon-raw.png -alpha off Drawerly/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
	magick $(DERIVED)/icon-raw.png -alpha off -resize 512x512 site/img/icon.png

screenshots: ## App Store screenshots (6.9" iPhone, 13" iPad) → screenshots/
	/opt/homebrew/bin/bash tools/store-shots.sh screenshots </dev/null

simulator: ## Create this project's own simulator if it does not exist
	@xcrun simctl list devices available | awk -v n='$(SIMULATOR) (' 'index($$0, n) {f = 1} END {exit !f}' || \
		xcrun simctl create '$(SIMULATOR)' '$(SIM_TYPE)' \
			"com.apple.CoreSimulator.SimRuntime.iOS-$(subst .,-,$(SIM_OS))"

build: generate ## Compile the app for the simulator
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) \
		-destination 'generic/platform=iOS Simulator' \
		-derivedDataPath $(DERIVED) build

test: generate simulator ## Run the unit and navigation tests on the simulator
	xcodebuild test -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(DERIVED) \
		-destination '$(DESTINATION)' -only-testing:DrawerlyTests \
		-only-testing:DrawerlyUITests/NavigationTests

l10n: build ## Fail if a UI string has no English translation
	python3 -I tools/l10n-missing.py

run: build simulator ## Install and launch on the simulator
	xcrun simctl boot '$(SIMULATOR)' 2>/dev/null || true
	open -a Simulator
	xcrun simctl install '$(SIMULATOR)' $(DERIVED)/Build/Products/Debug-iphonesimulator/$(SCHEME).app
	xcrun simctl launch '$(SIMULATOR)' $(BUNDLE_ID)

# The last line lets .githooks/pre-push skip a tree that already passed.
lint: ## Format and lint checks (run here and in pre-push, not in CI)
	xcrun swift-format lint --strict --recursive $(SWIFT_SOURCES)
	@git diff --quiet HEAD 2>/dev/null && git rev-parse 'HEAD^{tree}' >"$$(git rev-parse --git-path lint-ok)" || true

fmt: ## Format in place with the same swift-format lint checks against
	xcrun swift-format format --in-place --recursive $(SWIFT_SOURCES)

check: lint l10n test ## Everything that gates a release

release: check archive ipa ## Check, archive and export an uploadable .ipa

archive: generate ## Archive a signed Release build (auto signing)
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination 'generic/platform=iOS' -archivePath $(ARCHIVE) \
		-allowProvisioningUpdates archive

ipa: ## Export an uploadable .ipa from the archive (run `make archive` first)
	PATH="/usr/bin:/bin:/usr/sbin:/sbin:$$PATH" xcodebuild -exportArchive \
		-archivePath $(ARCHIVE) -exportOptionsPlist exportOptions.plist \
		-exportPath $(EXPORT) -allowProvisioningUpdates
	@echo "IPA → $(EXPORT)/$(SCHEME).ipa  (upload via Transporter)"

upload: ## Upload the archive to App Store Connect with Xcode's signed-in account (run `make archive` first)
	sed 's#<string>export</string>#<string>upload</string>#' exportOptions.plist > $(DERIVED)/upload-options.plist
	PATH="/usr/bin:/bin:/usr/sbin:/sbin:$$PATH" xcodebuild -exportArchive \
		-archivePath $(ARCHIVE) -exportOptionsPlist $(DERIVED)/upload-options.plist \
		-exportPath $(DERIVED)/upload -allowProvisioningUpdates

open: generate ## Open the project in Xcode
	open $(PROJECT)

clean: ## Remove build output
	rm -rf $(DERIVED) screenshots
