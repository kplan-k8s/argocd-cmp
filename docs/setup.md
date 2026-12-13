# Setting up the repository

What the release workflow (`.github/workflows/release.yml`) needs on GitHub, for the repository
owner `kplan-k8s`, a personal account (organisations have the same settings in the
organisation's settings).

1. **Actions allowed:** repository `argocd-cmp` → Settings → Actions → General → "Allow all actions and
   reusable workflows" (or at least GitHub's and Docker's). The workflow asks for
   `packages: write` itself; "Workflow permissions" can stay read-only.
2. **After the first release:** the package is created private. On
   `https://github.com/users/kplan-k8s/packages/container/cmp/settings`:
   - "Change package visibility" → Public (a public package cannot be made private again);
   - "Manage Actions access": the repository `argocd-cmp` has the role Write (the workflow that created
     the package gets it);
   - the package is linked to the repository `argocd-cmp` (by the image label
     `org.opencontainers.image.source`) and shows the README.
