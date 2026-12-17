IMAGE ?= ardour-win-builder
DEPS_IMAGE ?= ardour-win-deps
VERSION ?= 9.11
JOBS ?= 4
OUT ?= dist

BUILD_ARGS = --build-arg ARDOUR_VERSION=$(VERSION) --build-arg JOBS=$(JOBS)

.PHONY: all build deps image export clean

all: export

# Only build the dependency image (toolchain + cross libraries + source).
deps:
	docker build $(BUILD_ARGS) --target deps -t $(DEPS_IMAGE) .

# Build the full image (keeps the compiled build cached in Docker layers).
image:
	docker build $(BUILD_ARGS) --target builder -t $(IMAGE) .

# Build everything and export the installer into $(OUT).
export:
	rm -rf $(OUT)
	mkdir -p $(OUT)
	docker build $(BUILD_ARGS) --target export --output type=local,dest=$(OUT) .

build: export

clean:
	rm -rf $(OUT)
