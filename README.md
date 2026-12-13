# KPlan ArgoCD Config Management Plugin (CMP)

**KPlan** is a package manager for Kubernetes, built around the different roles involved.
Application developers package their application once, without piling up options to adapt it
to every environment. Platform operators describe their platform separately. An engine combines
the two into Kubernetes manifests at deploy time, ready for a GitOps tool such as Argo CD.

This repository is the ArgoCD Config Management Plugin.

## Usage

The plugin renders one instance per Argo CD Application: the directory of the instance in your
repository, with its `main.k`, its `kplan.yaml` naming the package and its lock file
`kplan.lock.yaml` (see the
[service owner tutorial](https://github.com/kplan-k8s/engine/blob/main/docs/tutorials/service-owner.md)):

```text
kplan.yaml                  the platform, for all instances below
broker/kplan.yaml           package: { type: oci, url: <registry>/messaging/mosquitto, version: 2.0.22 }
broker/kplan.lock.yaml      written by kplan resolve, committed
broker/main.k               the instance's settings
broker/kcl.mod              written by kplan run for local tests, not committed
```

The plugin runs `kplan render`, strictly from the lock file; it writes the instance's
`kcl.mod` itself.

The Application's `path` is the instance's directory. Its name is the instance's name: the
prefix of all resources the instance creates.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: broker
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/your-org/your-kplan-apps.git
    targetRevision: main
    path: broker
    plugin:
      name: kplan
  destination:
    server: https://kubernetes.default.svc
    namespace: mqtt
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

The render uses exactly what the lock file pins, pulling oci modules by digest; a missing or
stale lock fails the render. A pull request that changes a version therefore also brings the new
lock file (Renovate and a workflow can do both, see the tutorial).

**Many instances.** An ApplicationSet creates an Application per instance directory, e.g. for
every directory below `apps/` (an application made of several packages is several instances,
generated together the same way):

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: kplan-apps
  namespace: argocd
spec:
  goTemplate: true
  generators:
    - git:
        repoURL: https://github.com/your-org/your-kplan-apps.git
        revision: main
        directories:
          - path: apps/*
  template:
    metadata:
      name: "{{ .path.basename }}"
    spec:
      project: default
      source:
        repoURL: https://github.com/your-org/your-kplan-apps.git
        targetRevision: main
        path: "{{ .path.path }}"
        plugin:
          name: kplan
      destination:
        server: https://kubernetes.default.svc
        namespace: "{{ .path.basename }}"
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
```

**Plain KCL.** The plugin also renders KCL that isn't a KPlan instance, e.g. a few resources of
your own: with the plugin env `MODE=kcl`, it runs `kcl run` in the Application's path, with the
arguments in `KCL_ARGS` (separated by spaces; default: none, which runs the `.k` files of the
directory, or the entries of its `kcl.mod`). The preprocessors run first, as for instances.

```yaml
    plugin:
      name: kplan
      env:
        - { name: MODE, value: kcl }
        - { name: KCL_ARGS, value: "main.k" }   # optional; e.g. "*.k" or "-S items"
```

Argo CD expects a stream of resources, so the KCL has to print them, not a document of
top-level variables: `manifests.yaml_stream([...])` (`import manifests`), or a list in one
variable, printed with `KCL_ARGS: "-S items"`. Dependencies in a `kcl.mod` are downloaded into
`/tmp/kcl-modules` and kept there (`KCL_PKG_PATH` in the sidecar's `env` sets another place),
with the registry credentials of the Docker config; unlike instances, they have no lock file, no
mirror setting and no cache cleanup. An unknown `MODE` fails the render.

**Installation.** `argocd/` has the patches that add the plugin as a sidecar of the
repo-server: `argocd-repo-server-patch.yaml`, or `argocd-repo-server-patch-cm-age.yaml` with the
plugin configuration from `configmap.yaml` and an age key for sops-encrypted files (secret
`age`). Both set `KPLAN_REQUIRE_LOCK=true`. Private registries need credentials in a Docker
config file, mounted and named by `DOCKER_CONFIG`; private git sources of modules, the SSH
config and keys (or git credentials) of the user `argocd`. If renders of large repositories time
out, keep kplan's `KPLAN_TIMEOUT` (default `5m`) below the plugin's own time-out, so that its
error is reported. `render` writes only the manifests to stdout; `-v` and `-d` go to stderr.

**Cache:** kplan keeps the modules in `/tmp/kplan-cache` and removes those no render has
used for `KPLAN_CACHE_MAX_UNUSED_DAYS` days, 2 in the image. Argo CD calls the plugin for an
unchanged application only when its manifest cache expires (the repo server's
`--repo-cache-expiration`, default 24 h): with a longer expiration, set a larger value in the
sidecar's `env`. Modules removed too early are only downloaded again.

**Private registries and mirrors**, e.g. Harbor or the package registry of a Gitea instance: a
secret of type `kubernetes.io/dockerconfigjson` with an account that may pull (a Harbor robot
account, a Gitea token with package read access),

```sh
kubectl -n argocd create secret docker-registry kplan-registry \
  --docker-server=<registry host> --docker-username=<user> --docker-password=<token>
```

mounted into the sidecar as its Docker config, in the patch:

```yaml
      containers:
        - name: kplan-plugin
          env:
            - name: DOCKER_CONFIG
              value: /home/argocd/.docker
          volumeMounts:
            - mountPath: /home/argocd/.docker
              name: registry-auth
              readOnly: true
      volumes:
        - name: registry-auth
          secret:
            secretName: kplan-registry
            items:
              - key: .dockerconfigjson
                path: config.json
```

The plugin needs no mirror settings (`KPLAN_SCHEMA_OCI`, `KPLAN_KCL_OCI`): it renders from the
lock file, which records the URLs the lock workflow resolved, mirrors included; it only needs
read access to them. The application repository itself, e.g. on Gitea, is an ordinary Argo CD
repository (`argocd repo add <url> --username ... --password <token>`); the plugin gets its
checkout from the repo-server.

## In CI

The image is also the job container of KPlan's CI workflows: the lock workflow of a service
owner's repository ([the application specs repository](https://github.com/kplan-k8s/engine/blob/main/docs/guides/application-repository.md))
and the workflows of a [package library](https://github.com/kplan-k8s/package-template/blob/main/docs/setup.md). It
has `kcl`, `kplan`, `git`, `make` and `curl`, and runs as user 999 with the cache in `/tmp`:
jobs need no container options and no root, so a Gitea runner on Kubernetes runs them. Such jobs work in a directory of their own in `/tmp` and
write their Docker config to a `DOCKER_CONFIG` there. A mirror of the image in your registry
works the same; the workflows take it from the variable `KPLAN_CMP_IMAGE`.

## Image

Releases are published as `ghcr.io/kplan-k8s/cmp:<version>`, e.g. `ghcr.io/kplan-k8s/cmp:0.12.2`
(linux/amd64). There is no `latest`: name the version in the sidecar.

### In your own registry

Without access to `ghcr.io` (or to keep what you run), copy the image into your registry, e.g.
Harbor or Gitea's container registry, by a Harbor replication rule or proxy cache, or by hand:

```sh
docker pull ghcr.io/kplan-k8s/cmp:0.12.2
docker tag ghcr.io/kplan-k8s/cmp:0.12.2 <registry>/<project>/cmp:0.12.2
docker push <registry>/<project>/cmp:0.12.2
```

Name it in the sidecar (`image:` in the patch) and in the CI workflows (variable
`KPLAN_CMP_IMAGE`). The cluster then needs a pull secret for it, unless the registry project is
public.

## Build container image

Prerequisites: Docker CLI and a running Docker daemon.

```bash
make build      # image <CUSTOM_OCI>/cmp:<version>, version from ARG VERSION in the Dockerfile
make push       # test builds: pushes it to CUSTOM_OCI (wrapper settings, or the Makefile)
```

To build your own image, e.g. with kplan from a mirror on your Gitea, set the build argument
`KPLAN_GIT` to the git base it is cloned from (`<base>/cli.git`, with the tag `KPLAN_VERSION`), and
push to your registry:
`docker build . --build-arg KPLAN_GIT=https://<gitea>/<owner> -t <registry>/<project>/cmp:<version>`
For a private repository, put a token with read access into `repo-token.txt` (ignored by git):
`make build` passes it as build secret, as does `--secret id=git_token,src=repo-token.txt`.

## Release

1. Raise `ARG VERSION` (and `KPLAN_VERSION`, if kplan changed) in the Dockerfile, commit.
2. Tag the commit with the version and push the tag: `git tag 0.12.2 && git push origin 0.12.2`.

The workflow `.github/workflows/release.yml` checks that the tag is `ARG VERSION`
(`make version-check`), builds the image and pushes it to `ghcr.io/<repository owner>/cmp`, signed
in with the workflow's own token.

The repository needs some settings for that: [setup](docs/setup.md).

## License

Apache-2.0, see [LICENSE](LICENSE). Copyright The KPlan authors.

The image also contains third-party software under its own licences: kcl (Apache-2.0), sops
(MPL-2.0) and Debian packages such as git, openssh-client and make (mostly GPL). Their sources are
available from Debian, for the image's release of `debian:stable-slim`
([sources.debian.org](https://sources.debian.org/)).
