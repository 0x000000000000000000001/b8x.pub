FROM golang:1.27-bookworm AS golang
FROM rust:1.96.0-bookworm AS rust
FROM python:3.13-slim-bookworm AS python
FROM ${DOCKER_IMAGE_PREFIX}/${DOCKER_IMAGE_NODE}

# Go
COPY --from=golang /usr/local/go /usr/local/go
ENV PATH="/usr/local/go/bin:$${PATH}"

# Rust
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

# .NET 8
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y curl ca-certificates && \
    curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh && \
    bash /tmp/dotnet-install.sh --channel 8.0 --install-dir /usr/share/dotnet && \
    ln -sf /usr/share/dotnet/dotnet /usr/local/bin/dotnet && \
    rm -f /tmp/dotnet-install.sh && \
    apt-get clean && rm -rf /var/lib/apt/lists/*
ENV DOTNET_ROOT=/usr/share/dotnet \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1

# Java 17
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y openjdk-17-jdk-headless && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Spago must have the same version than the one used in the local host
# (e.g. for .lock compatibility between local and prod envs).
RUN npm install -g purescript spago@$SPAGO_VERSION nodemon ulid
ENV NODE_PATH=/usr/local/lib/node_modules

# purjs (official JS compiler; native checksummed binary for linux/amd64 and linux/arm64)
RUN curl -fsSL "https://raw.githubusercontent.com/0x000000000000000000001/purjs/v$PURJS_VERSION/install.sh" \
    | sh -s -- --version "$PURJS_VERSION" --dir /usr/local/bin && \
    purjs --version

# octopurs (multi-tier polyglot PureScript compiler and PID 1 supervisor)
RUN curl -fsSL "https://raw.githubusercontent.com/0x000000000000000000001/octopurs/v$OCTOPURS_VERSION/install.sh" \
    | sh -s -- --version "$OCTOPURS_VERSION" --prefix /opt/octopurs && \
    ln -sfn /opt/octopurs/bin/octopurs /usr/local/bin/octopurs && \
    octopurs --version

# PHP 8.4
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y apt-transport-https ca-certificates curl && \
    curl -sSLo /usr/share/keyrings/deb.sury.org-php.gpg https://packages.sury.org/php/apt.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/deb.sury.org-php.gpg] https://packages.sury.org/php/ $$(. /etc/os-release && echo $$VERSION_CODENAME) main" > /etc/apt/sources.list.d/php.list && \
    apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get -qq install -y php8.4-cli php8.4-mbstring php8.4-xml php8.4-curl php8.4-pgsql php8.4-gd php8.4-gmp unzip && \
    curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

# PECL Extensions & SPX Profiler
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y php-pear php8.4-dev gcc make git zlib1g-dev libevent-dev libssl-dev libevent-2.1-7 libevent-extra-2.1-7 libevent-openssl-2.1-7 && \
    yes "" | pecl install event && \
    echo "extension=event.so" > /etc/php/8.4/cli/conf.d/30-event.ini && \
    git clone https://github.com/NoiseByNorthwest/php-spx.git /tmp/php-spx && \
    cd /tmp/php-spx && \
    phpize && \
    ./configure && \
    make && make install && \
    echo "extension=spx.so" > /etc/php/8.4/cli/conf.d/20-spx.ini && \
    rm -rf /tmp/php-spx && \
    apt-get remove -y php-pear php8.4-dev make git libevent-dev libssl-dev && \
    apt-get autoremove -y && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

