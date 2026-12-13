#! /bin/bash

# run pre-processors
PREPROC_DIR="${ARGOCD_ENV_PREPROC_DIR:-./preprocessors}"
if [ -d "${PREPROC_DIR}" ]; then
  echo "Scanning for scripts in ${PREPROC_DIR}" >&2
  # Find all files in the directory, sort them alphabetically, and execute them
  for script in $(find "${PREPROC_DIR}" -maxdepth 1 -type f | sort); do
    if [ -x "$script" ]; then
      echo "- Running preprocessor: $script" >&2
      "$script"
    else
      echo "- Running preprocessor via bash: $script" >&2
      bash "$script"
    fi
  done
fi

# render: the KPlan instance (default), or, with the plugin env MODE=kcl, plain KCL in the
# Application's path: kcl run with KCL_ARGS (separated by spaces), e.g. "main.k", "*.k", "-S items"
case "${ARGOCD_ENV_MODE:-kplan}" in
  kplan)
    top="$(git rev-parse --show-toplevel)"
    kplan render "${top}" "${ARGOCD_APP_SOURCE_PATH}"
    ;;
  kcl)
    # modules of a kcl.mod in the sidecar's writable /tmp, unless set otherwise
    export KCL_PKG_PATH="${KCL_PKG_PATH:-/tmp/kcl-modules}"
    # shellcheck disable=SC2086 # KCL_ARGS: separate arguments, globs (*.k) expanded
    exec kcl run ${ARGOCD_ENV_KCL_ARGS:-}
    ;;
  *)
    echo "plugin env MODE=${ARGOCD_ENV_MODE}: use kplan (default) or kcl" >&2
    exit 1
    ;;
esac
