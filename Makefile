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

# CI
ci: bootstrap generate analyze test
