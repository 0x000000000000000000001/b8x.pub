FROM golang:1.27-bookworm AS golang
FROM rust:1.96.0-bookworm AS rust
FROM python:3.13-slim-bookworm AS python
FROM ${DOCKER_IMAGE_PREFIX}/${DOCKER_IMAGE_NODE}

# Edit if you want to force a rebuild.
# Also fixes a bug around siblings on buildx, or changed files.
LABEL cache_bust="py313_uv_fastembed_2026_12_29"

# Go (needed by octopurs to compile @Go workers on ctl)
COPY --from=golang /usr/local/go /usr/local/go
ENV PATH="/usr/local/go/bin:$${PATH}"

# Rust (needed by octopurs to compile @Rust workers on ctl)
COPY --from=rust /usr/local/cargo /usr/local/cargo
COPY --from=rust /usr/local/rustup /usr/local/rustup
ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH="/usr/local/cargo/bin:$${PATH}"

# Python 3.13 + uv + OpenMP (needed >= 3.12 by octopurs/pypurs for @Python workers + fastembed ONNX)
COPY --from=python /usr/local/bin/python3* /usr/local/bin/
COPY --from=python /usr/local/bin/pip3* /usr/local/bin/
COPY --from=python /usr/local/lib/libpython3* /usr/local/lib/
COPY --from=python /usr/local/lib/python3.13 /usr/local/lib/python3.13
COPY --from=python /usr/local/include/python3.13 /usr/local/include/python3.13
RUN ldconfig && \
    ln -sf /usr/local/bin/python3 /usr/local/bin/python && \
    apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y curl ca-certificates libgomp1 && \
    curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin sh && \
    apt-get clean && rm -rf /var/lib/apt/lists/* && \
    python3 --version && uv --version
ENV UV_PYTHON_PREFERENCE=only-system \
    UV_PROJECT_ENVIRONMENT=/var/www/b8x/run/bak/python/octo/.venv-linux \
    OCTO_PYTHON=/var/www/b8x/run/bak/python/octo/.venv-linux/bin/python3

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y \
    git \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# PHP 8.4 + Composer (needed by octopurs for @PHP workers on ctl)
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y apt-transport-https ca-certificates curl && \
    curl -sSLo /usr/share/keyrings/deb.sury.org-php.gpg https://packages.sury.org/php/apt.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/deb.sury.org-php.gpg] https://packages.sury.org/php/ $$(. /etc/os-release && echo $$VERSION_CODENAME) main" > /etc/apt/sources.list.d/php.list && \
    apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get -qq install -y php8.4-cli php8.4-mbstring php8.4-xml php8.4-curl php8.4-pgsql php8.4-gd php8.4-gmp unzip && \
    curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer && \
    apt-get clean && rm -rf /var/lib/apt/lists/* && \
    php -v

# Docker CLI
RUN curl -fsSL https://get.docker.com -o get-docker.sh && \ 
    sh get-docker.sh

# Spago must have the same version than the one used in the local host
# (e.g. for .lock compatibility between local and prod envs).
RUN npm install -g purescript spago@$SPAGO_VERSION nodemon

# purjs (official JS compiler; native checksummed binary for linux/amd64 and linux/arm64)
RUN curl -fsSL "https://raw.githubusercontent.com/0x000000000000000000001/purjs/v$PURJS_VERSION/install.sh" \
    | sh -s -- --version "$PURJS_VERSION" --dir /usr/local/bin && \
    purjs --version

# octopurs (multi-tier polyglot PureScript compiler and PID 1 supervisor)
RUN curl -fsSL "https://raw.githubusercontent.com/0x000000000000000000001/octopurs/v$OCTOPURS_VERSION/install.sh" \
    | sh -s -- --version "$OCTOPURS_VERSION" --prefix /opt/octopurs && \
    ln -sfn /opt/octopurs/bin/octopurs /usr/local/bin/octopurs && \
    octopurs --version

