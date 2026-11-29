APP := .build/Better Stats.app

# SwiftPM updates the release symlink for standard builds. Custom flags may move the output.
APP_BIN_DIR = $$(swift build $(APP_BUILD_FLAGS) -c release --show-bin-path)
ifeq ($(strip $(filter-out --arch arm64 x86_64,$(APP_BUILD_FLAGS)) $(SWIFTPM_BUILD_DIR)),)
APP_BIN_DIR := .build/release
endif

.PHONY: app test
app:
	# AppKit checks the linked SDK to enable modern chrome; keep macOS 12 as the minimum.
	swift build $(APP_BUILD_FLAGS) -c release --product BetterStats -Xswiftc -warnings-as-errors \
		-Xlinker -platform_version -Xlinker macos -Xlinker 12.0 -Xlinker "$$(xcrun --sdk macosx --show-sdk-version)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp Resources/CompiledIcon/Assets.car Resources/CompiledIcon/BetterStats.icns "$(APP)/Contents/Resources/"
	cp Resources/Info.plist "$(APP)/Contents/"
	@if [ -n "$${RELEASE_VERSION:-}" ]; then \
		plutil -replace CFBundleShortVersionString -string "$$RELEASE_VERSION" "$(APP)/Contents/Info.plist" && \
		plutil -replace CFBundleVersion -string "$$RELEASE_VERSION" "$(APP)/Contents/Info.plist"; \
	fi
	cp LICENSE Resources/Stats-LICENSE "$(APP)/Contents/Resources/"
	@bin="$(APP_BIN_DIR)" && cp "$$bin/BetterStats" "$(APP)/Contents/MacOS/"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

test:
	swift test -Xswiftc -warnings-as-errors
