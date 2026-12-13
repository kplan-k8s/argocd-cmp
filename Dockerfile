# syntax=docker/dockerfile:1.7

# Build the Go CLIs outside the runtime image.
# Pin versions so the CMP image is reproducible.
ARG VERSION=0.12.2
ARG KPLAN_VERSION=0.12.2
ARG GO_VERSION=1.27
ARG KCL_VERSION=v0.13.1
ARG SOPS_VERSION="3.13.3"
# git base kplan is cloned from: <base>/cli.git
ARG KPLAN_GIT=https://github.com/kplan-k8s

#
# stage: sops
#
FROM ghcr.io/getsops/sops:v${SOPS_VERSION} AS sops-source

#
# stage: kcl
#
# The release binary of the KCL project, as the engine's CI uses it; building it from source takes
# most of the build time. `kcl version` checks that it runs on Debian, like the final image.
FROM golang:${GO_VERSION} AS build-kcl
ARG KCL_VERSION

RUN mkdir -p /out \
    && curl -fsSL "https://github.com/kcl-lang/cli/releases/download/${KCL_VERSION}/kcl-${KCL_VERSION}-linux-amd64.tar.gz" \
        | tar -xz -C /out kcl \
    && /out/kcl version

#
# stage: kplan
#
# The optional build secret git_token is for a private repository; it is sent as a header,
# so it end up neither in the image nor in a URL.
FROM golang:${GO_VERSION} AS build-kplan
ARG KPLAN_VERSION
ARG KPLAN_GIT

RUN --mount=type=secret,id=git_token,required=false \
    --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    set -e; \
    if [ -s /run/secrets/git_token ]; then \
        auth="Authorization: Basic $(printf 'x-access-token:%s' "$(cat /run/secrets/git_token)" | base64 -w0)"; \
    else auth=""; fi; \
    git -c http.extraHeader="${auth}" clone --quiet --depth 1 --branch "${KPLAN_VERSION}" "${KPLAN_GIT}/cli.git" /src \
    && cd /src \
    && CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.version=${KPLAN_VERSION}" -o /out/kplan ./cmd/kplan \
    && test -x /out/kplan


#
# stage: final image
#
FROM debian:stable-slim

# ca-certificates is needed for Git/OCI TLS; make and curl for CI jobs running in this image (the
# package library's workflows; the lock workflow's comment on the pull request), which may not
# run as root to install them.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates git openssh-client age make curl \
    && rm -rf /var/lib/apt/lists/*

ENV HOME=/home/argocd
# kplan's cache in the sidecar's writable /tmp volume (its default, ~/.cache/kplan, may be
# read-only in the sidecar)
ENV KPLAN_CACHEDIR=/tmp/kplan-cache
# Argo CD renders at least once a day (its manifest cache, --repo-cache-expiration, default
# 24h): modules unused for 2 days are no longer needed
ENV KPLAN_CACHE_MAX_UNUSED_DAYS=2

RUN mkdir -p \
        /home/argocd/cmp-server/config \
        /home/argocd/cmp-server/plugins \
        /home/argocd/scripts \
        /home/argocd/.config \
    && chown -R 999:999 /home/argocd

# Rarely changing binaries first, kplan last.
COPY --from=sops-source /usr/local/bin/sops /usr/local/bin/sops
COPY --from=build-kcl /out/kcl /usr/local/bin/kcl
COPY --from=build-kplan /out/kplan /usr/local/bin/kplan

# Argo CD
# - CMP sidecars conventionally run as UID 999.
# - discovers plugin configuration here for a sidecar CMP.
COPY --chown=999:999 argocd/plugin.yaml /home/argocd/cmp-server/config/plugin.yaml
COPY --chown=999:999 argocd/kplan-init.sh /home/argocd/scripts
COPY --chown=999:999 argocd/kplan-generate.sh /home/argocd/scripts

# Links the image on ghcr.io to its repository (README, access).
LABEL org.opencontainers.image.source=https://github.com/kplan-k8s/argocd-cmp \
      org.opencontainers.image.description="KPlan config management plugin for Argo CD" \
      org.opencontainers.image.licenses=Apache-2.0

USER 999:999
WORKDIR /home/argocd/cmp-server
