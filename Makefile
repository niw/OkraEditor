NAME := OkraEditor

SWIFTFORMAT := Scripts/swiftformat

SOURCE_DIRECTORIES := OkraEditor OkraEditorTests OkraEditorUITests OkraEditorCore OkraEditorKit

PROJECT_PATH := $(NAME).xcodeproj
BUILD_PATH := .build
# Kept outside `BUILD_PATH` so that `clean` does not remove it, and GitHub Actions caches it.
CLONED_SOURCE_PACKAGES_PATH := .source_packages

XCODEBUILD_TEST := xcodebuild \
	-project $(PROJECT_PATH) \
	-scheme $(NAME) \
	-destination 'platform=macOS' \
	-derivedDataPath $(BUILD_PATH) \
	-clonedSourcePackagesDirPath $(CLONED_SOURCE_PACKAGES_PATH) \
	test \
	CODE_SIGN_IDENTITY=-

.PHONY: format
format:
	$(SWIFTFORMAT) $(SOURCE_DIRECTORIES)

.PHONY: lint
lint:
	$(SWIFTFORMAT) $(SOURCE_DIRECTORIES) --lint

.PHONY: clean
clean:
	$(RM) -r $(BUILD_PATH)

.PHONY: test
test:
	$(XCODEBUILD_TEST) -testPlan $(NAME)

.PHONY: ui-test
ui-test:
	$(XCODEBUILD_TEST) -testPlan $(NAME)UI
