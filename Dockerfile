
# =========================
# STAGE 0 - SET BASE IMAGES
# =========================

# Set the base image with an arg, e.g.
# ARG BASE_IMAGE=python:3.15-slim-trixie
#
# Debian trixie (13) based images are used because they ship OpenSSL 3.5 (LTS), which
# supports post-quantum key exchange (ML-KEM hybrids, enabled by default in TLS 1.3).
ARG BASE_IMAGE=python:3.15-slim-trixie
ARG DEV_BASE_IMAGE=mcr.microsoft.com/devcontainers/python:3-3.15-trixie
ARG UV_IMAGE=ghcr.io/astral-sh/uv:0.13.12
ARG BIOME_IMAGE=ghcr.io/biomejs/biome:2.6.10
ARG RUFF_IMAGE=ghcr.io/astral-sh/ruff:0.17.6


# ================================
# STAGE 1 - GDAL BUILD FROM SOURCE
# ================================

FROM ${BASE_IMAGE} AS builder
LABEL stage=builder

ARG PYTHON_SHORT_VERSION=3.15
ARG PROJ_VERSION=9.9.0
ARG GDAL_VERSION=3.13.3

# This is the verison of numpy against which gdal python/numpy bindings are built.
# It won't be copied into your stack. If you install numpy in a python project that
# uses this container, you should be able to vary the numpy version according to 
# your needs, *provided the C headers are compatible*. Sometimes, the numpy C headers
# change, so if you get segmentation faults ensure you have a compatible version of
# numpy installed.
ARG NUMPY_VERSION=2.5.5

# Drop the stale Yarn APT repo inherited from the upstream MS devcontainer
# Python base image; its signing key (62D54FD4003F6525) is no longer fetchable,
# which breaks `apt-get update` here and in any downstream consumer that calls it
# (notably the common-utils devcontainer feature with upgradePackages=true).
RUN rm -f /etc/apt/sources.list.d/yarn.list \
          /etc/apt/sources.list.d/yarn.sources \
          /etc/apt/trusted.gpg.d/yarn*.gpg \
          /usr/share/keyrings/yarn*.gpg \
 && sed -i '/dl\.yarnpkg\.com/d' /etc/apt/sources.list 2>/dev/null || true

# Install proj, geos, libkml and build tools needed to compile gdal
# Note: libxml2-dev are used to bring the slim base python images inline with the dev base images
RUN apt-get update -y && \
    apt-get upgrade -y && \
    export DEBIAN_FRONTEND=noninteractive && \
    apt-get install -y --fix-missing --no-install-recommends \
        g++ cmake build-essential ninja-build \
        python3-numpy python3-setuptools \
        libkml-dev \
        libgeos-dev \
        libtiff-dev \
        libcurl4-openssl-dev \
        libhdf5-dev \
        libxml2-dev \
        libopenjp2-7-dev libjpeg-dev libwebp-dev libpng-dev \
        libdeflate-dev zlib1g-dev libzstd-dev libexpat-dev \
        libpq-dev libsqlite3-dev sqlite3 \
        pkg-config patchelf curl swig git && \
    apt-get clean && \
    rm -rf /var/cache/apt/lists

RUN ldconfig

# Install the specified version of numpy; cmake will pick up the header files and build gdal against them
# Note: setuptools is also required as it's not bundled on python:slim base images (but is present with devcontainers)
RUN pip install --root-user-action ignore setuptools numpy==${NUMPY_VERSION}

ENV PROJ_INSTALL_PREFIX=/proj

COPY scripts/split-debug-info.sh /usr/local/bin/split-debug-info

RUN mkdir -p proj \
    && curl -L https://github.com/OSGeo/PROJ/archive/${PROJ_VERSION}.tar.gz | tar xz -C proj --strip-components=1\
    && export PROJ_DB_CACHE_PARAM="" \
    && cd proj \
    && CFLAGS='-DPROJ_RENAME_SYMBOLS -O2 -g' CXXFLAGS='-DPROJ_RENAME_SYMBOLS -DPROJ_INTERNAL_CPP_NAMESPACE -O2 -g' \
        cmake . \
            -G Ninja \
            -DBUILD_SHARED_LIBS=ON \
            -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_INSTALL_PREFIX=${PROJ_INSTALL_PREFIX} \
            -DBUILD_TESTING=OFF \
            $PROJ_DB_CACHE_PARAM \
    && ninja \
    && DESTDIR="/build" ninja install \
    && cd .. \
    && rm -rf proj \
    && PROJ_SO=$(readlink -f /build${PROJ_INSTALL_PREFIX}/lib/libproj.so | awk 'BEGIN {FS="libproj.so."} {print $2}') \
    && PROJ_SO_FIRST=$(echo $PROJ_SO | awk 'BEGIN {FS="."} {print $1}') \
    && mv /build${PROJ_INSTALL_PREFIX}/lib/libproj.so.${PROJ_SO} /build${PROJ_INSTALL_PREFIX}/lib/libinternalproj.so.${PROJ_SO} \
    && ln -s libinternalproj.so.${PROJ_SO} /build${PROJ_INSTALL_PREFIX}/lib/libinternalproj.so.${PROJ_SO_FIRST} \
    && ln -s libinternalproj.so.${PROJ_SO} /build${PROJ_INSTALL_PREFIX}/lib/libinternalproj.so \
    && rm /build${PROJ_INSTALL_PREFIX}/lib/libproj.*  \
    && split-debug-info /build_debug /build${PROJ_INSTALL_PREFIX}/lib/libinternalproj.so.${PROJ_SO} /build${PROJ_INSTALL_PREFIX}/bin/* \
    && patchelf --set-soname libinternalproj.so.${PROJ_SO_FIRST} /build${PROJ_INSTALL_PREFIX}/lib/libinternalproj.so.${PROJ_SO} \
    && for i in /build${PROJ_INSTALL_PREFIX}/bin/*; do patchelf --replace-needed libproj.so.${PROJ_SO_FIRST} libinternalproj.so.${PROJ_SO_FIRST} $i; done

# Build GDAL
RUN export PYTHON_EXACT_VERSION=$(python --version | sed 's/Python //') \
    && mkdir -p /gdal/build \
    && curl -L https://github.com/OSGeo/gdal/archive/refs/tags/v${GDAL_VERSION}.tar.gz | tar xz -C gdal --strip-components=1 \
    && cd /gdal/build \
    # -Wno-psabi avoid 'note: parameter passing for argument of type 'std::pair<double, double>' when C++17 is enabled changed to match C++14 in GCC 10.1' on arm64
    && CFLAGS='-DPROJ_RENAME_SYMBOLS -O2 -g' CXXFLAGS='-DPROJ_RENAME_SYMBOLS -DPROJ_INTERNAL_CPP_NAMESPACE -O2 -g -Wno-psabi' \
        cmake .. \
        -G Ninja \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_BUILD_TYPE=Release \
        -DGDAL_FIND_PACKAGE_PROJ_MODE=MODULE \
        -DPROJ_INCLUDE_DIR="/build${PROJ_INSTALL_PREFIX-/usr/local}/include" \
        -DPROJ_LIBRARY="/build${PROJ_INSTALL_PREFIX-/usr/local}/lib/libinternalproj.so" \
        -DBUILD_TESTING=OFF \
        -DPython_LOOKUP_VERSION=$PYTHON_EXACT_VERSION \
        -DBUILD_PYTHON_BINDINGS=ON \
        -DGDAL_USE_TIFF_INTERNAL=ON \
        -DGDAL_USE_GEOTIFF_INTERNAL=ON \
        -DGDAL_ENABLE_DRIVER_COG=ON \
    && ninja \
    && DESTDIR="/build" ninja install \
    && cd ../.. \
    && rm -rf gdal \
    && mkdir -p /build_gdal_python/usr/lib \
    && mkdir -p /build_gdal_python/usr/bin \
    && mkdir -p /build_gdal_version_changing/usr/include \
    && mv /build/usr/lib/python*            /build_gdal_python/usr/lib \
    && mv /build/usr/lib                    /build_gdal_version_changing/usr \
    && mv /build/usr/include/gdal_version.h /build_gdal_version_changing/usr/include \
    && mv /build/usr/bin/*.py               /build_gdal_python/usr/bin \
    && mv /build/usr/bin                    /build_gdal_version_changing/usr \
    && split-debug-info /build_debug \
        /build_gdal_version_changing/usr/lib/*-linux-gnu/* \
        /build_gdal_python/usr/lib/python*/*-packages/osgeo/*.so \
        /build_gdal_version_changing/usr/bin/*

# Build crc32c to avoid annoying warnings
RUN git clone https://github.com/google/crc32c \
    && cd crc32c \
    && git submodule update --init --recursive \
    && mkdir build \
    && cd build \
    && cmake \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DCRC32C_BUILD_TESTS=no \
        -DCRC32C_BUILD_BENCHMARKS=no \
        -DBUILD_SHARED_LIBS=yes \
        .. \
    && make all \
    && DESTDIR=/build_crc32c make install \
    && cd ../.. \
    && rm -rf crc32c


FROM scratch AS gdal-runtime
COPY --from=builder /build/usr/share/gdal/ /usr/share/gdal/
COPY --from=builder /build/usr/include/ /usr/include/
COPY --from=builder /build_gdal_python/usr/ /usr/
COPY --from=builder /build_gdal_version_changing/usr/ /usr/
COPY --from=builder /build/proj/bin/* /usr/bin/
COPY --from=builder /build/proj/lib/libinternalproj.so* /usr/lib/
COPY --from=builder /build/proj/share/proj /usr/share/proj
COPY --from=builder /build_crc32c/ /

FROM scratch AS gdal-debug-info
COPY --from=builder /build_debug/ /


# =============================
# STAGE 2 - Distroless uv image
# =============================
FROM ${UV_IMAGE} AS uv


# ======================================
# STAGE 2b - Distroless biome/ruff images
# ======================================
FROM ${BIOME_IMAGE} AS biome
FROM ${RUFF_IMAGE} AS ruff


# ==========================================
# STAGE 3 - Final slim image with built GDAL
# ==========================================
FROM ${BASE_IMAGE} AS slim
LABEL stage=slim

COPY scripts/install-runtime-deps.sh scripts/check-gdal-linkage.sh /usr/local/bin/

# Dependencies for working with geo tools, KML libraries, HDF5 (for pytables) and some useful others
RUN install-runtime-deps.sh

COPY --from=gdal-runtime / /

# Install uv package manager, binding for use by vscode user
COPY --from=uv /uv /uvx /bin/

# Enable python to find the osgeo package (from osgeo import gdal, osr)
ARG PYTHON_SHORT_VERSION=3.15
ENV PYTHONPATH="/usr/lib/python${PYTHON_SHORT_VERSION}/site-packages"

# Set folder for proj.db 
ENV PROJ_DATA=/usr/share/proj

RUN uv pip install --system --no-binary google-crc32c google-crc32c

# Configure installed libs
RUN ldconfig && check-gdal-linkage.sh


FROM slim AS slim-debug
LABEL stage=slim-debug

COPY --from=gdal-debug-info / /

RUN apt-get update -y \
    && apt-get install -y --no-install-recommends gdb valgrind \
    && apt-get clean \
    && rm -rf /var/cache/apt/lists


# =======================================================
# STAGE 4 - Final dev image with built GDAL and Dev tools
# =======================================================
FROM ${DEV_BASE_IMAGE} AS dev
LABEL stage=dev

# Drop the stale Yarn APT repo inherited from the upstream MS devcontainer
# Python base image (see comment in the builder stage above for details).
RUN rm -f /etc/apt/sources.list.d/yarn.list \
          /etc/apt/sources.list.d/yarn.sources \
          /etc/apt/trusted.gpg.d/yarn*.gpg \
          /usr/share/keyrings/yarn*.gpg \
 && sed -i '/dl\.yarnpkg\.com/d' /etc/apt/sources.list 2>/dev/null || true

COPY scripts/install-runtime-deps.sh scripts/check-gdal-linkage.sh /usr/local/bin/

# Dependencies for working with geo tools, KML libraries, HDF5 (for pytables) and some useful others
RUN install-runtime-deps.sh

COPY --from=gdal-runtime / /
COPY --from=gdal-debug-info / /

# Install uv package manager, binding for use by vscode user
COPY --from=uv /uv /uvx /bin/

# Enable python to find the osgeo package (from osgeo import gdal, osr)
ARG PYTHON_SHORT_VERSION=3.15
ENV PYTHONPATH="/usr/lib/python${PYTHON_SHORT_VERSION}/site-packages"

# Set folder for proj.db 
ENV PROJ_DATA=/usr/share/proj

RUN uv pip install --system --no-binary google-crc32c google-crc32c

# Configure installed libs
RUN ldconfig && check-gdal-linkage.sh

RUN apt-get update -y \
    && apt-get install -y --no-install-recommends gdb valgrind \
    && apt-get clean \
    && rm -rf /var/cache/apt/lists

# NOTE: This build stage must only be run using mcr devcontainer base 
# images, as it requires the vscode user to be present.
ARG NON_ROOT_USER=vscode

# Install Node.js (for building frontends)
#   Floats to the latest LTS release at build time, so each release picks up the current LTS
ARG NODE_VERSION="lts/*"
RUN su $NON_ROOT_USER -c "umask 0002 && . /usr/local/share/nvm/nvm.sh && nvm install ${NODE_VERSION} 2>&1"

# Install direnv, to automatically load/unload environment variables from a project's .envrc
#   The hooks are added to the system-wide rc files (rather than ~/.zshrc and ~/.bashrc) so they
#   still apply if a downstream devcontainer replaces the user's own rc files.
RUN apt-get update -y \
    && apt-get install -y --no-install-recommends direnv \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && echo 'command -v direnv >/dev/null 2>&1 && eval "$(direnv hook zsh)"' >> /etc/zsh/zshrc \
    && echo 'command -v direnv >/dev/null 2>&1 && eval "$(direnv hook bash)"' >> /etc/bash.bashrc

# Install formatters/linters (single static binaries, independent of node):
#   - biome for json, yaml, markdown, js/ts, css etc
#   - ruff for python
# Use them from pre-commit with `language: system` hooks (see the README); the vscode
# extensions (biomejs.biome, charliermarsh.ruff) can be pointed at these binaries.
COPY --from=biome /usr/local/bin/biome /usr/local/bin/biome
COPY --from=ruff /ruff /usr/local/bin/ruff

# Install Oh-My-Zsh shell
#    - af-magic theme because it's most similar to the git colour scheme
#    - git, ssh mapped to your local machine
#    - command history search enabled
#    - command history file file mapped into the .devcontainer folder to enable reuse between container builds
ARG ZSH_HISTORY_FILE="/workspace/.devcontainer/.zsh_history"
ENV HISTFILE="${ZSH_HISTORY_FILE}"
RUN sh -c "$(wget -O- https://github.com/deluan/zsh-in-docker/releases/download/v1.1.1/zsh-in-docker.sh)" -- \ 
    -t af-magic \
    -p git -p ssh-agent -p 'history-substring-search' \
    -a 'bindkey "\$terminfo[kcuu1]" history-substring-search-up' \
    -a 'bindkey "\$terminfo[kcud1]" history-substring-search-down'

# Install spaceship theme and terminal prompt onto oh-my-zsh
RUN git clone https://github.com/spaceship-prompt/spaceship-prompt.git "/home/${NON_ROOT_USER}/.oh-my-zsh/custom/themes/spaceship-prompt" --depth=1 && \
    ln -s "/home/${NON_ROOT_USER}/.oh-my-zsh/custom/themes/spaceship-prompt/spaceship.zsh-theme" "/home/${NON_ROOT_USER}/.oh-my-zsh/custom/themes/spaceship.zsh-theme"

# The non-root user defined in the devcontainer.json file needs write permission to /usr/local/src
# in order for poetry to install git dependencies (this is where it clones them).
# Other installers (e.g. the austin profiling tool) will also require access to this directory
RUN mkdir -p /usr/local && chown -R ${NON_ROOT_USER} /usr/local

# Install austin for code profiling
RUN cd /usr/local/src && \
    git clone --depth=1 https://github.com/P403n1x87/austin.git && \
    cd /usr/local/src/austin && \
    autoreconf --install && \
    ./configure && \
    make && \
    make install

# Install actionlint (GitHub Actions workflow linter) and shellcheck for
# linting workflow files locally before pushing. Both are no-Node tools:
# actionlint is a static Go binary; shellcheck is a native apt package.
# TARGETARCH is populated automatically by buildx for multi-platform builds.
ARG ACTIONLINT_VERSION=1.7.12
ARG TARGETARCH
RUN apt-get update -y \
    && apt-get install -y --no-install-recommends shellcheck \
    && apt-get clean \
    && rm -rf /var/cache/apt/lists \
    && case "${TARGETARCH}" in \
         amd64|arm64) ACTIONLINT_ARCH="${TARGETARCH}" ;; \
         *) echo "Unsupported TARGETARCH for actionlint: ${TARGETARCH}" && exit 1 ;; \
       esac \
    && cd /tmp \
    && ACTIONLINT_TARBALL="actionlint_${ACTIONLINT_VERSION}_linux_${ACTIONLINT_ARCH}.tar.gz" \
    && ACTIONLINT_CHECKSUMS="actionlint_${ACTIONLINT_VERSION}_checksums.txt" \
    && curl -fsSL -O \
         "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/${ACTIONLINT_TARBALL}" \
    && curl -fsSL -O \
         "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/${ACTIONLINT_CHECKSUMS}" \
    && grep " ${ACTIONLINT_TARBALL}$" "${ACTIONLINT_CHECKSUMS}" | sha256sum -c - \
    && tar -xzf "${ACTIONLINT_TARBALL}" -C /usr/local/bin actionlint \
    && rm "${ACTIONLINT_TARBALL}" "${ACTIONLINT_CHECKSUMS}" \
    && actionlint -version \
    && shellcheck --version

# Make sure that if you install requests, it can find the Certificate Authority bundle.
# Overcomes this issue: https://github.com/python-poetry/poetry/issues/1012
RUN export PYTHON_VERSION=`python -c 'import sys; print("{0}.{1}".format(*sys.version_info[:2]))'` && \
    mkdir -p /home/vscode/.local/lib/python${PYTHON_VERSION}/site-packages/certifi/ && \
    ln -s $(python -c "import certifi; print(certifi.where())") /home/vscode/.local/lib/python${PYTHON_VERSION}/site-packages/certifi/cacert.pem && \
    chown -R ${NON_ROOT_USER}:${NON_ROOT_USER} /home/${NON_ROOT_USER}/.local

# Setting this ensures print statements and log messages promptly appear
ENV PYTHONUNBUFFERED=TRUE

# Tell zsh where you want to store history
#     This folder is mapped into the container, so that history will persist over container rebuilds.
#
#     !!!IMPORTANT!!!
#     Make sure your .zsh_history file is NOT committed into your repository, as it can contain
#     sensitive information. You should add
#         .devcontainer/.zsh_history
#     to your .gitignore file.
#
WORKDIR /workspace
ENV HISTFILE="/workspace/.devcontainer/.zsh_history"

# # Overcome the fact that yarn don't bother putting their keys on the ring (required for installing sshd feature)...
# # https://github.com/yarnpkg/yarn/issues/7866#issuecomment-1404052064
# RUN curl -sS https://dl.yarnpkg.com/debian/pubkey.gpg | sudo gpg --dearmour -o "/usr/share/keyrings/yarn-keyring.gpg" & \
#     echo "deb [signed-by=/usr/share/keyrings/yarn-keyring.gpg] https://dl.yarnpkg.com/debian stable main" | tee /etc/apt/sources.list.d/yarn.list & \
#     gpg --refresh-keys & \
#     apt-get update -y
