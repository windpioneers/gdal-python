#!/usr/bin/env bash
# Build the example devcontainer (examples/devcontainer) on a gdal-python dev image, then smoke
# test the tools it relies on inside it.
#
# Usage: .github/scripts/test-example.sh <gdal-python-dev-image> [--build-only]
#   e.g. .github/scripts/test-example.sh windpioneers/gdal-python:<release-name>-gdal-3.13.3-python-3.15-dev
#
# --build-only builds the example without running the smoke test. Use it to check the example
# against an older release, which may not have all the tools the example uses.
set -euo pipefail

image="${1:?usage: $0 <gdal-python-dev-image> [--build-only]}"
mode="${2:-}"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
example="${repo_root}/examples/devcontainer"
tag="gdal-python-example:test"

echo "==> Building the example devcontainer on ${image}"
docker build \
    --file "${example}/.devcontainer/Dockerfile" \
    --build-arg "GDAL_PYTHON_IMAGE=${image}" \
    --tag "${tag}" \
    "${example}"

if [ "${mode}" = "--build-only" ]; then
    exit 0
fi

docker run --rm \
    --user vscode \
    --volume "${example}:/example:ro" \
    --volume "${repo_root}/.github/scripts/smoke-test-devcontainer.sh:/usr/local/bin/smoke-test:ro" \
    --entrypoint bash \
    "${tag}" \
    /usr/local/bin/smoke-test /example
