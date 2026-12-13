# Makefile for a custom KPlan module repository: a package, platform, handler or engine.
# From the KPlan engine's docs/templates/Makefile.module (see docs/guides/module-makefile.md).
# Targets of the kplan wrapper: check, build, push. For a platform, `make check` also checks the
# docs and renders the test instances in apps/ (section "Platform" at the end).

# Local settings of the kplan wrapper, if any; public defaults otherwise.
KPLAN_SETTINGS ?= $(firstword $(wildcard ../kplan-settings.mk ../../kplan-settings.mk))
-include $(patsubst %kplan-settings.mk,%kplan-local.mk,$(KPLAN_SETTINGS)) $(KPLAN_SETTINGS)
# OCI base `make push` publishes this module to: $(CUSTOM_OCI)/$(MODULE). Outside the wrapper,
# set it here, e.g. CUSTOM_OCI ?= registry.example.com/kplan
CUSTOM_OCI ?=

MODULE ?= cmp
VERSION ?= $(shell grep "^ARG VERSION=" Dockerfile | sed -e 's,.*=\(.*\).*,\1,')
# Registry the image is pushed to: CUSTOM_OCI, for test builds. Releases go to the public
# ghcr.io/kplan-k8s, by the workflow .github/workflows/release.yml (REGISTRY=ghcr.io/kplan-k8s).
REGISTRY ?= $(or $(CUSTOM_OCI),<CUSTOM_OCI>)
IMAGE    ?= $(REGISTRY)/$(MODULE):$(VERSION)
# git tag of the checked out commit, if any
TAG      ?= $(shell git describe --tags --exact-match 2>/dev/null)

# Token to clone from private repository (build secret git_token), if repo-token.txt exists.
REPO_TOKEN ?= $(if $(wildcard repo-token.txt),--secret id=git_token$(,)src=repo-token.txt)
, := ,

all:
	@echo "Make targets"
	@echo "  build          Build container image $(IMAGE)"
	@echo "  verbose        Verbose build container image $(IMAGE)"
	@echo "  push           Push the image to $(IMAGE)"
	@echo "  version-check  Check that the git tag of the commit is the version in the Dockerfile"
	@echo ""
	@echo "Releasing: push a git tag; the workflow publishes ghcr.io/kplan-k8s/$(MODULE):<tag>"

.PHONY: all build verbose push version-check

build:
	docker build . -t $(IMAGE) $(REPO_TOKEN)

verbose:
	docker build . --progress=plain -t $(IMAGE) $(REPO_TOKEN)

push:
	docker push $(IMAGE)

version-check:
	@test -n '$(TAG)' || { echo "the commit has no tag"; exit 1; }
	@test '$(TAG)' = '$(VERSION)' || { echo "tag $(TAG) differs from VERSION $(VERSION) in the Dockerfile"; exit 1; }
	@echo "version $(VERSION) tagged"
