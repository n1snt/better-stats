APP := .build/Better Stats.app
.DEFAULT_GOAL := app

.PHONY: app app-executable test
app-executable:
	# AppKit checks the linked SDK to enable modern chrome; keep macOS 12 as the minimum.
	swift build $(APP_BUILD_FLAGS) -c release --product BetterStats -Xswiftc -warnings-as-errors \
		-Xlinker -platform_version -Xlinker macos -Xlinker 12.0 -Xlinker "$$(xcrun --sdk macosx --show-sdk-version)"
ifeq ($(APP_EXECUTABLE),)
app: app-executable
endif
app:
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	sh scripts/build-icon.sh "$(APP)/Contents/Resources"
	cp Resources/Info.plist "$(APP)/Contents/"
	@if [ -n "$${RELEASE_VERSION:-}" ]; then \
		plutil -replace CFBundleShortVersionString -string "$$RELEASE_VERSION" "$(APP)/Contents/Info.plist" && \
		plutil -replace CFBundleVersion -string "$$RELEASE_VERSION" "$(APP)/Contents/Info.plist"; \
	fi
	cp LICENSE Resources/Stats-LICENSE "$(APP)/Contents/Resources/"
ifneq ($(APP_EXECUTABLE),)
	cp "$(APP_EXECUTABLE)" "$(APP)/Contents/MacOS/BetterStats"
else
	@bin=.build/release; \
	if [ -n "$${SWIFTPM_BUILD_DIR:-}" ] || { [ -n "$(APP_BUILD_FLAGS)" ] && [ "$(APP_BUILD_FLAGS)" != '--arch arm64 --arch x86_64' ]; }; then \
		bin=$$(swift build $(APP_BUILD_FLAGS) -c release --show-bin-path) || exit; \
	fi; \
	cp "$$bin/BetterStats" "$(APP)/Contents/MacOS/"
endif
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

test:
	swift test -Xswiftc -warnings-as-errors
