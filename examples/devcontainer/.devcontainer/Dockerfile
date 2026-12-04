# check=skip=InvalidDefaultArgInFrom

# The gdal-python image to build from is set in devcontainer.json (build.args.GDAL_PYTHON_IMAGE),
# so there's a single place to update when you move to a new release.
#   Find releases at https://github.com/windpioneers/gdal-python/releases
ARG GDAL_PYTHON_IMAGE
FROM ${GDAL_PYTHON_IMAGE}

# Install any extra system packages your project needs, e.g:
# RUN apt-get update -y \
#     && apt-get install -y --no-install-recommends <packages> \
#     && rm -rf /var/lib/apt/lists/*

# Install your python dependencies with uv (already installed in the image)
#
#    The osgeo (gdal) python bindings are installed into the system python, so either install your
#    dependencies into the system python too, or create your virtualenv with --system-site-packages
#    so that `from osgeo import gdal` still works.
#
#    It's possible to install dependencies at build time with a cache, like this:
# COPY pyproject.toml uv.lock ./
# RUN --mount=type=cache,target=/root/.cache/uv \
#     uv export --frozen --no-hashes > /tmp/requirements.txt \
#     && uv pip install --system -r /tmp/requirements.txt
#
#    However, it's usually simpler to install them in .devcontainer/postattach.sh

USER vscode
