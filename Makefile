APP := .build/Better Stats.app

.PHONY: app test
app:
	swift build -c release --product BetterStats -Xswiftc -warnings-as-errors
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp Resources/Info.plist "$(APP)/Contents/"
	cp LICENSE Resources/Stats-LICENSE "$(APP)/Contents/Resources/"
	cp "$$(swift build -c release --show-bin-path)/BetterStats" "$(APP)/Contents/MacOS/"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

test:
	swift test -Xswiftc -warnings-as-errors
