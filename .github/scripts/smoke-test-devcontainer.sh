#!/usr/bin/env bash
# Smoke test the tools a downstream devcontainer relies on. Runs inside the example devcontainer
# as the vscode user (see test-example.sh).
#
# Usage: smoke-test-devcontainer.sh <path-to-example-files>
set -euo pipefail

example="${1:?usage: $0 <path-to-example-files>}"
export PATH="${HOME}/.local/bin:${PATH}"

step() { printf '\n==> %s\n' "$*"; }

step "Tool versions"
python --version
python -c "import ssl; print(ssl.OPENSSL_VERSION)"
python -c "from osgeo import gdal, ogr, osr; print('GDAL python bindings', gdal.__version__)"
gdalinfo --version
echo "node $(node --version), npm $(npm --version)"
uv --version
biome --version
ruff --version
echo "direnv $(direnv version)"

step "direnv loads .envrc in zsh and bash"
envrc_dir="$(mktemp -d)"
echo 'export SMOKE_TEST=loaded' > "${envrc_dir}/.envrc"
direnv allow "${envrc_dir}"
for shell in zsh bash; do
    # Interactive shells, so the hooks in the system rc files are loaded. The single quotes are
    # deliberate: the expression is expanded by the inner shell.
    # shellcheck disable=SC2016
    result="$("${shell}" -ic 'cd "$1" && _direnv_hook >/dev/null 2>&1; echo "SMOKE_TEST=${SMOKE_TEST:-unset}"' _ "${envrc_dir}" 2>/dev/null | tail -n 1)"
    echo "${shell}: ${result}"
    [ "${result}" = "SMOKE_TEST=loaded" ]
done

step "postattach.sh and the pre-commit hooks work in a repository made from the example"
repo="$(mktemp -d)"
cp -R "${example}/." "${repo}"
cd "${repo}"
printf 'import os\n\n\ndef main():\n    return os.getcwd()\n' > example.py
git init --quiet
git add --all
sh .devcontainer/postattach.sh
pre-commit run --all-files --show-diff-on-failure

step "All checks passed"
