#!/usr/bin/env bash
# Build the example devcontainer (examples/devcontainer) on a gdal-python dev image, then smoke
# test the tools it relies on inside it.
#
# Usage: .github/scripts/test-example.sh <gdal-python-dev-image>
#   e.g. .github/scripts/test-example.sh windpioneers/gdal-python:<release-name>-gdal-3.13.3-python-3.15-dev
set -euo pipefail

image="${1:?usage: $0 <gdal-python-dev-image>}"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
example="${repo_root}/examples/devcontainer"
tag="gdal-python-example:test"

echo "==> Building the example devcontainer on ${image}"
docker build \
    --file "${example}/.devcontainer/Dockerfile" \
    --build-arg "GDAL_PYTHON_IMAGE=${image}" \
    --tag "${tag}" \
    "${example}"

docker run --rm \
    --user vscode \
    --volume "${example}:/example:ro" \
    --volume "${repo_root}/.github/scripts/smoke-test-devcontainer.sh:/usr/local/bin/smoke-test:ro" \
    --entrypoint bash \
    "${tag}" \
    /usr/local/bin/smoke-test /example
