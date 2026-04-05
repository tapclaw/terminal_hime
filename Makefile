.PHONY: all bootstrap clean native-ios native-android generate run-ios run-android ci

all: bootstrap generate

# Dart/Flutter
bootstrap:
	melos bootstrap

clean:
	melos clean
	$(MAKE) -C native/ghostty clean
	$(MAKE) -C native/mosh clean

generate:
	melos run generate

analyze:
	melos run analyze

format:
	melos run format:fix

test:
	melos run test

# Native library builds
native-ios: ghostty-ios mosh-ios
native-android: ghostty-android mosh-android

ghostty-ios:
	$(MAKE) -C native/ghostty ios

ghostty-android:
	$(MAKE) -C native/ghostty android

mosh-ios:
	$(MAKE) -C native/mosh ios

mosh-android:
	$(MAKE) -C native/mosh android

# Run app
run-ios:
	cd apps/terminal_hime && flutter run -d iPhone

run-android:
	cd apps/terminal_hime && flutter run -d android

# Release iOS — build IPA and upload to App Store Connect
APP_DIR     := apps/terminal_hime
IPA_DIR     := $(APP_DIR)/build/ios/ipa

release-ios: build-ipa upload-ios

build-ipa:
	cd $(APP_DIR) && flutter build ipa \
		--export-options-plist=ios/ExportOptions.plist

upload-ios:
	xcrun altool --upload-app \
		--type ios \
		--file "$$(ls $(IPA_DIR)/*.ipa)" \
		--username $(APPLE_ID) \
		--password $(APPLE_APP_SPECIFIC_PASSWORD)

# CI
ci: bootstrap generate analyze test
