# Python + Geo Tools container images

[Find all images and tags on dockerhub](https://hub.docker.com/r/windpioneers/gdal-python)

Can be used to develop and productionise a geodjango project or other scientific / geospatial services.

A range of tools are included - the most important version changes being gdal and python.

But, these tools and configuration can change and be quite fast moving compared to the underlying stack.
So, we use a release name in combination with the key versions of gdal and python to form image tags.

The tag format is:

```
windpioneers/gdal-python:<release-name>-gdal-<gdal-version>-python-<python-version>-<build-mode>
```

Examples:

- `windpioneers/gdal-python:<release-name>-gdal-3.13.3-python-3.15-dev`,
- `windpioneers/gdal-python:<release-name>-gdal-3.13.3-python-3.14-slim`, or
- `windpioneers/gdal-python:<release-name>-gdal-3.13.3-python-3.13-slim-debug`

Current releases are built for python 3.13, 3.14 and 3.15, for both `linux/amd64` and `linux/arm64`.

You'll want to check the [release notes](https://github.com/windpioneers/gdal-python/releases) for this repository to understand what's in the different named releases.

## For development

Images with the `-dev` tag suffix are based on Microsoft devcontainers, which are useful universally, but especially as a base for `.devcontainer`s and remote code collaboration in VSCode.

These images include additional development features, including:

- A fully set up `zsh` terminal with `oh-my-zsh`, that maps git and SSH to your local machine (seamless git commands and shortcuts from inside your container)
- `uv` pre-installed
- Node.js (the latest LTS at the time of the release, managed with `nvm`) pre-installed for building frontends
- [Biome](https://biomejs.dev) and [Ruff](https://docs.astral.sh/ruff/) pre-installed at `/usr/local/bin/biome` and `/usr/local/bin/ruff`, enabling format-on-save within vscode. Biome formats and lints JSON, YAML, Markdown, JS/TS, CSS and more; ruff formats and lints python. Both are standalone binaries (no dependency on node or your python environment). See [Using biome and ruff with pre-commit](#using-biome-and-ruff-with-pre-commit).
- [direnv](https://direnv.net/) pre-installed and hooked into both `zsh` and `bash`, so environment variables in a project's `.envrc` are loaded automatically when you `cd` into it. See [Using direnv](#using-direnv).
- `gdb`, `valgrind` and debug symbols for GDAL and PROJ (see [Debugging native crashes](#debugging-native-crashes))
- `actionlint` and `shellcheck`, for linting GitHub Actions workflows and shell scripts
- Austin profiler, allowing flame-graph visualisation of python process memory and CPU requirements for optimisation

## For production

Images with the `-slim` tag suffix are based on python's `slim-trixie` images, providing a minimal installation of OS dependencies for quick and low-memory container orchestration, and low memory usage in serverless environments.

Of course, these images have none of the developer tools installed but do have `uv` for installation of your app dependencies.

If you end up needing a development dependency in production (for some reason), that's not a fundamental problem - the `-dev` images shouldn't introduce any insecurities, but will take longer to pass through build process, and cost more to run day-to-day.

## Security and OpenSSL

All images are based on Debian 13 (trixie), which ships OpenSSL 3.5 (an LTS release). OpenSSL 3.5 supports the
post-quantum ML-KEM key exchange, and uses the hybrid `X25519MLKEM768` group by default for TLS 1.3, so
connections to servers that support it are protected against "harvest now, decrypt later" attacks.
OS packages are upgraded at build time, so a fresh release picks up the latest Debian security patches.

You can check the version in a running container with:

```
python -c "import ssl; print(ssl.OPENSSL_VERSION)"
```

## Debugging native crashes

GDAL and PROJ are compiled once per release, python version and architecture, and the same binaries are copied into the `-slim`, `-slim-debug` and `-dev` images.

All shipped binaries are stripped. Their debug symbols are split into `/usr/lib/debug/.build-id/` and included only in:

- `-dev` images, alongside `gdb` and `valgrind`.
- `-slim-debug` images: the `-slim` image plus the debug symbols, `gdb` and `valgrind`, for reproducing a production crash against the exact production binaries.

`gdb` and `valgrind` pick the symbols up automatically by build ID.

## Geo Tools

Included in the geo stack is:

- libkml (Google's version, which is compatible with various features used in Google Maps and Earth that the default `libkml` isn't)
- GDAL (compiled against the Google libkml)
- GEOS
- PROJ

## Using a `.devcontainer`

[`examples/devcontainer`](examples/devcontainer) is a complete, tested starting point for a repository that develops in one of the `-dev` images. Copy its contents into the root of your repository:

| File | Purpose |
| --- | --- |
| [`.devcontainer/devcontainer.json`](examples/devcontainer/.devcontainer/devcontainer.json) | Container and vscode settings: the image to use, format-on-save with biome and ruff, extensions, ptrace for debuggers and profilers |
| [`.devcontainer/Dockerfile`](examples/devcontainer/.devcontainer/Dockerfile) | Builds on the gdal-python image; add your own system packages and dependencies here |
| [`.devcontainer/postattach.sh`](examples/devcontainer/.devcontainer/postattach.sh) | Runs each time vscode attaches: git settings, pre-commit installation and hooks |
| [`.pre-commit-config.yaml`](examples/devcontainer/.pre-commit-config.yaml) | biome and ruff hooks using the binaries in the image (see [below](#using-biome-and-ruff-with-pre-commit)) |
| [`biome.json`](examples/devcontainer/biome.json) | biome configuration |
| [`pyproject.toml`](examples/devcontainer/pyproject.toml) | ruff configuration (add your project's metadata and dependencies) |
| [`.envrc`](examples/devcontainer/.envrc) | Environment variables, loaded by direnv (see [below](#using-direnv)) |
| [`.gitignore`](examples/devcontainer/.gitignore) | Keeps secrets (`.env`) and shell history out of git |

Then set the image you want in `devcontainer.json` (`build.args.GDAL_PYTHON_IMAGE`), pinned to a [release](https://github.com/windpioneers/gdal-python/releases).

These are opinionated settings, which you can change for yourself. For a customised terminal prompt, see the optional
[zsh configuration example](examples/zshrc-configuration).

Every release checks the example by building it on each new `-dev` image and running its pre-commit hooks and tools; the results are shown in the release notes.

## Using direnv

[direnv](https://direnv.net/) is installed in the `-dev` images and hooked into `zsh` and `bash` (via `/etc/zsh/zshrc` and
`/etc/bash.bashrc`, so it keeps working even if you replace your `~/.zshrc`). To use it, add a `.envrc` to your repository
(see the [example](examples/devcontainer/.envrc)), then approve it once, from a terminal in the container:

```
direnv allow
```

direnv refuses to load a `.envrc` until it's been allowed, and asks again whenever it changes, so you can review any edits before
they run. Approvals are stored in `~/.local/share/direnv`, so they're lost when the container is rebuilt; you can uncomment
`direnv allow .` in `postattach.sh` if you're happy to trust the `.envrc` in your repository.

Notes:

- The shell hook only affects terminals. To make vscode itself (the python extension, test runner, debugger) see the same
  variables, install the `mkhl.direnv` extension, as in the example `devcontainer.json`.
- Never commit secrets in `.envrc`: keep them in a git-ignored `.env` and load it with `dotenv_if_exists`, as in the example.

## Using biome and ruff with pre-commit

Biome and ruff are installed in the `-dev` images as standalone binaries. Rather than having pre-commit download its own copies
(the [official biome hooks](https://github.com/biomejs/pre-commit) use `language: node`, so they also pull in a separate Node.js),
the example [`.pre-commit-config.yaml`](examples/devcontainer/.pre-commit-config.yaml) uses `local` hooks with `language: system`,
which call the binaries already in the container. That's faster, and guarantees that pre-commit, your editor and everyone else
on the same image release use exactly the same versions, so formatting never flip-flops.

Notes:

- `--write`/`--fix` apply safe fixes and formatting; pre-commit then fails the commit if files changed, so you can review and re-stage.
  To check without modifying files (e.g. in CI), use `biome ci`, `ruff check` and `ruff format --check` instead.
- `--files-ignore-unknown=true` stops biome complaining about file types it doesn't handle (e.g. `.py`), and
  `--no-errors-on-unmatched` stops it failing when a commit contains no files it handles.
- Biome doesn't handle python, and ruff only handles python, so the two never fight over a file.
- Configure ruff in your `pyproject.toml` (or `ruff.toml`) as usual; `--force-exclude` makes it respect your configured excludes
  even though pre-commit passes file names explicitly.
- `language: system` needs the binaries on the `PATH`, so the hooks run inside the devcontainer. If you also run pre-commit in CI
  outside the container, either run it in the `-dev` image or install matching versions first, e.g.
  `curl -fsSL -o /usr/local/bin/biome https://github.com/biomejs/biome/releases/download/@biomejs/biome@2.6.10/biome-linux-x64 && chmod +x /usr/local/bin/biome`
  and `uv tool install ruff==0.17.6`.
- Migrating from prettier, black, isort or flake8: delete those hooks (e.g. `mirrors-prettier`), run `biome migrate prettier` to carry
  your prettier settings across, and set ruff's `line-length` to match your old black setting.

## Developing this stack

Containers are built and tagged in a matrix, allowing us to add gdal/python versions whilst also evolving the other development tools at the same time.

1. Python versions are set in the `setup` job, and tool versions in the `env` block, of `.github/workflows/release.yml`.

2. Additional other edits or installs can be made in the dockerfile.

3. Build the image locally just to check it works. You won't push it from your machine, so don't need to tag it (here we tag as `local-gdal-python` so you can build locally and try it out). We support `linux/amd64` and `linux/arm64`, so make sure images build for both.

   ```
   docker buildx build --platform linux/arm64 --platform linux/amd64 --build-arg BASE_IMAGE=python:3.15-slim-trixie --build-arg DEV_BASE_IMAGE=mcr.microsoft.com/devcontainers/python:3-3.15-trixie --build-arg PYTHON_SHORT_VERSION=3.15 --target dev -t local-gdal-python .
   ```

   You can check the example devcontainer against your local image (single platform, loaded into docker with `--load`) with:

   ```
   .github/scripts/test-example.sh local-gdal-python
   ```

4. Once satisfied that your dockerfile builds, push or merge your code to main branch. Pull requests lint the example
   devcontainer, scripts and workflows; the example itself is built and tested by the release workflow (step 6).

5. Go to GitHub actions and manually run the build-release workflow, this will assign the release a `coolname`.
   Each architecture builds natively on its own runner, and layers are cached between runs, so GDAL is only recompiled when
   its inputs change.

6. When the workflow finishes, review the draft release (including the example devcontainer check results) and publish it.
