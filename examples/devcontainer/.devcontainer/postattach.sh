#!/bin/sh

# Tools installed with `uv tool install` live here
export PATH="${HOME}/.local/bin:${PATH}"

# ..Install your dependencies here, e.g:
# uv pip install --system -r requirements-dev.txt

# Auto set up remote when pushing new branches
git config --global push.autoSetupRemote true

# Allow git (and so pre-commit) to work in the mounted repository
git config --global --add safe.directory /workspace

# Install pre-commit, then its hooks (see .pre-commit-config.yaml)
command -v pre-commit >/dev/null 2>&1 || uv tool install pre-commit
pre-commit install --install-hooks

# Trust this repository's .envrc, so direnv loads it in every terminal.
#   Only do this if you're happy to trust whatever is committed to .envrc;
#   otherwise, run `direnv allow` yourself after reviewing it.
# direnv allow .
