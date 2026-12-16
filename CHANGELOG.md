# Changelog

Decisions about the Argo CD plugin image, with their reasons; newest first. Versions are the
image's (`ARG VERSION` in the Dockerfile); each names the kplan-cli it contains.

## 2026-12-16

- 0.13.0: kplan 0.13.0 (platforms from layered directories: `kplan platform build`, `list`,
  `affected`; `kplan versions list`).

## 2026-12-13

- 0.12.2: kplan 0.12.2 (package categories with several path elements).
- 0.12.1: kplan 0.12.1 (fixes for macOS; built with the latest Go release, as before).
- The release workflow no longer passes `CLI_TOKEN`: the cli repository is public. Building from a
  private repository, e.g. a mirror, still takes a token (`repo-token.txt`).
- 0.12.0: kplan 0.12.0, the renamed kplan-cli: the image has `/usr/local/bin/kplan`, no longer
  `kplan-cli`; workflows calling `kplan-cli` in the image change to `kplan`.
- Licence: Apache-2.0, copyright "The KPlan authors". The licence of what KPlan builds on
  (Kubernetes, Argo CD, KCL), permissive so that organisations can build private engines,
  packages and platforms on it, with a patent grant. The templates are MIT-0, the package library
  MPL-2.0. The image carries the label `org.opencontainers.image.licenses`;
  the README points to Debian's sources for the GPL software in it.

## 2026-12-11

- The repository's GitHub settings for the release workflow moved from the README to
  `docs/setup.md`, as in the package template.

## 2026-12-10

- The repository is named `argocd-cmp`, so that its purpose is clear at a glance; the image keeps
  its name, `ghcr.io/kplan-k8s/cmp`, which workflows, mirrors and Argo CD patches refer to.

## 2026-11-14

- 0.10.7: plain KCL: with the plugin env `MODE=kcl`, the plugin runs `kcl run` (`KCL_ARGS`) in
  the Application's path instead of `kplan-cli render`, so that one sidecar also serves KCL
  without KPlan. Dependencies go to a writable `/tmp/kcl-modules`.

## 2026-11-13

- 0.10.5: `KPLAN_CACHE_MAX_UNUSED_DAYS=2`: Argo CD calls the plugin at least once a day (its
  manifest cache expires after 24 h), so lock workspaces older than that are unused.

## 2026-10-31

- 0.10.4: `curl` in the image, for the lock workflow's comment on the pull request.

## 2026-10-30

- 0.10.2: `make` in the image, for CI jobs that may not run as root: the image is also the job
  container of the KPlan workflows, which a Gitea runner on Kubernetes runs without container
  options.
- Private registries: the pull secret becomes the sidecar's Docker config; mirrors need no
  settings in the plugin, as lock files record the URLs.

## 2026-10-29

- The cache is in `/tmp` (`KPLAN_CACHEDIR`), the only writable place in the sidecar.

## 2026-10-27

- One Argo CD Application per instance directory; several instances through an ApplicationSet.

## 2026-10-26

- First version, released to `ghcr.io/kplan-k8s/cmp` by a workflow on version tags. kcl comes
  from its release binary; kplan-cli is built from its repository.
