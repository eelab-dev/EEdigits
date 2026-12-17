# Stage 1: Icarus Verilog Builder
FROM alpine:latest AS iverilog-builder

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    git \
    bison \
    flex \
    gperf \
    autoconf \
    zlib-dev \
    linux-headers

# Clone Icarus Verilog repository
WORKDIR /build
RUN git clone https://github.com/steveicarus/iverilog.git . && git rev-parse HEAD > /source-version

# Build and install
RUN sh autoconf.sh && \
    ./configure && \
    make -j$(nproc) && \
    make install

# Stage 2: Yosys Builder
FROM alpine:latest AS yosys-builder

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    clang \
    bison \
    flex \
    readline-dev \
    gawk \
    tcl-dev \
    libffi-dev \
    git \
    pkgconf \
    python3 \
    zlib-dev \
    flex-dev \
    cmake

# Clone Yosys repository
WORKDIR /build
RUN git clone https://github.com/YosysHQ/yosys.git . && git rev-parse HEAD > /source-version
RUN git submodule update --init --recursive

# Apply fix for missing unistd.h in linux_perf.cc
RUN sed -i '/#include <stdlib.h>/a #include <unistd.h>' passes/cmds/linux_perf.cc

# Build and install
RUN cmake -DCMAKE_INSTALL_PREFIX=/usr/local -B build . && \
    cmake --build build -j$(nproc) && \
    cmake --install build

# Stage 3: Z3 Builder
FROM alpine:latest AS z3-builder

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    git \
    python3 \
    cmake

# Clone Z3 repository
WORKDIR /build
RUN git clone https://github.com/Z3Prover/z3.git . && git rev-parse HEAD > /source-version

# Build and install
WORKDIR /build/build
RUN cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local .. && \
    make -j$(nproc) && \
    make install

# Stage 4: Bitwuzla Builder
FROM alpine:latest AS bitwuzla-builder

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    git \
    python3 \
    meson \
    ninja \
    cmake \
    gmp-dev \
    mpfr-dev \
    pkgconf \
    curl \
    tar

# Clone Bitwuzla repository
WORKDIR /build
RUN git clone https://github.com/bitwuzla/bitwuzla.git . && git rev-parse HEAD > /source-version

# Disable LTO to avoid GCC/Alpine fortified vsnprintf inlining failures at link time.
RUN ./configure.py release --shared --no-lto --prefix=/usr/local && \
    cd build && \
    ninja -j$(nproc) && \
    ninja install && \
    (strip /usr/local/bin/bitwuzla 2>/dev/null || true) && \
    (strip /usr/local/lib/libbitwuzla*.so* 2>/dev/null || true)

# Stage 5: CVC5 Builder
FROM alpine:latest AS cvc5-builder

# Bypass PEP 668 externally-managed-environment restriction in alpine
ENV PIP_BREAK_SYSTEM_PACKAGES=1

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    git \
    python3 \
    py3-pip \
    cmake \
    gmp-dev \
    bash \
    curl \
    zip

# Helper script to resolve latest stable cvc5-X.Y.Z tag.
COPY Docker/scripts/resolve_cvc5_tag.py /usr/local/bin/resolve_cvc5_tag.py
RUN chmod +x /usr/local/bin/resolve_cvc5_tag.py

# Clone CVC5 repository (auto-resolve latest stable tag by default)
WORKDIR /build
RUN set -e; \
    tag="$(/usr/local/bin/resolve_cvc5_tag.py)"; \
    echo "Using CVC5 tag: $tag"; \
    git clone --branch "$tag" --depth 1 https://github.com/cvc5/cvc5.git . && git rev-parse HEAD > /source-version

# Configure, build, and install (unrestricted build)
RUN ./configure.sh unrestricted --auto-download --prefix=/usr/local --no-pyvenv && \
    cd build && \
    make -j$(nproc) && \
    make install && \
    (strip /usr/local/bin/cvc5 2>/dev/null || true) && \
    (strip /usr/local/lib/libcvc5*.so* /usr/local/lib/libpoly*.so* 2>/dev/null || true)

# Stage 6: Yices2 Builder
FROM alpine:latest AS yices2-builder

RUN apk add --no-cache \
    build-base \
    git \
    gmp-dev \
    gperf \
    autoconf \
    automake \
    libtool

WORKDIR /build
RUN git clone https://github.com/SRI-CSL/yices2.git . && \
    git rev-parse HEAD > /source-version && \
    autoconf && \
    ./configure --prefix=/usr/local && \
    make -j"$(nproc)" && \
    make install

# Stage 7: SymbiYosys (sby) Builder
FROM alpine:latest AS sby-builder

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    git \
    python3

# Clone SymbiYosys repository
WORKDIR /build
RUN git clone https://github.com/YosysHQ/sby.git . && git rev-parse HEAD > /source-version

# Install
RUN make install

# Stage 8: Verible Downloader
FROM alpine:latest AS verible-downloader

RUN apk add --no-cache curl tar gzip

WORKDIR /verible

# Resolve the latest tag without relying on the unauthenticated GitHub API.
RUN set -eu; \
    case "$(uname -m)" in \
        x86_64) arch=x86_64 ;; \
        aarch64) arch=arm64 ;; \
        *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;; \
    esac; \
    releases=https://github.com/chipsalliance/verible/releases; \
    redirect=$(curl -fsSI --retry 3 -o /dev/null -w '%{redirect_url}' "$releases/latest"); \
    case "$redirect" in \
        "$releases/tag/"?*) tag=${redirect##*/} ;; \
        *) echo "Unexpected Verible release redirect: $redirect" >&2; exit 1 ;; \
    esac; \
    url="$releases/download/$tag/verible-$tag-linux-static-$arch.tar.gz"; \
    echo "$tag" > /source-version; \
    echo "Downloading Verible from $url"; \
    curl -fsSL --retry 3 -o /tmp/verible.tar.gz "$url"; \
    tar -xzf /tmp/verible.tar.gz --strip-components=1 -C /verible

# Stage 9: Final
FROM alpine:latest

# Refresh packages inherited from the base image as well as new dependencies.
RUN apk upgrade --no-cache && apk add --no-cache \
    libstdc++ \
    gmp \
    mpfr \
    readline \
    zlib \
    tcl \
    python3 \
    py3-click \
    libffi \
    graphviz \
    zip \
    make \
    bash \
    git \
    coreutils \
    ncurses-terminfo-base

# Create a non-root user for devcontainer usage
RUN adduser -D -s /bin/bash coder && \
    mkdir -p /workspace && \
    chown -R coder:coder /workspace

# Copy Icarus Verilog artifacts
COPY --from=iverilog-builder /usr/local/bin/iverilog /usr/local/bin/iverilog
COPY --from=iverilog-builder /usr/local/bin/iverilog-vpi /usr/local/bin/iverilog-vpi
COPY --from=iverilog-builder /usr/local/bin/vvp /usr/local/bin/vvp
COPY --from=iverilog-builder /usr/local/lib/ivl /usr/local/lib/ivl

# Copy Yosys artifacts
COPY --from=yosys-builder /usr/local/bin/yosys* /usr/local/bin/
COPY --from=yosys-builder /usr/local/share/yosys /usr/local/share/yosys

# Copy Z3 artifacts
COPY --from=z3-builder /usr/local/bin/z3 /usr/local/bin/z3
COPY --from=z3-builder /usr/local/lib/libz3* /usr/local/lib/
COPY --from=z3-builder /usr/local/include/z3* /usr/local/include/

# Copy Bitwuzla artifacts
COPY --from=bitwuzla-builder /usr/local/bin/bitwuzla /usr/local/bin/bitwuzla-real
COPY --from=bitwuzla-builder /usr/local/lib/libbitwuzla* /usr/local/lib/

# Copy Yices2 artifacts
COPY --from=yices2-builder /usr/local/bin/yices* /usr/local/bin/
#COPY --from=yices2-builder /usr/local/lib/libyices* /usr/local/lib/

# Copy CVC5 artifacts
COPY --from=cvc5-builder /usr/local/bin/cvc5 /usr/local/bin/cvc5
COPY --from=cvc5-builder /usr/local/lib/libcvc5* /usr/local/lib/
COPY --from=cvc5-builder /usr/local/lib/libpoly* /usr/local/lib/

# Copy Sby artifacts
COPY --from=sby-builder /usr/local/bin/sby* /usr/local/bin/
COPY --from=sby-builder /usr/local/share/yosys/python3 /usr/local/share/yosys/python3

# Copy Verible artifacts
COPY --from=verible-downloader /verible/bin/* /usr/local/bin/

# Yosys smtbmc invokes Bitwuzla with a legacy `--smt2` flag. Newer Bitwuzla
# uses `--lang smt2` instead, so wrap `bitwuzla` to translate.
COPY Docker/scripts/bitwuzla_wrapper.py /usr/local/bin/bitwuzla
RUN chmod +x /usr/local/bin/bitwuzla

# Convenience alias (optional) for explicit SMT2 invocation.
RUN ln -sf /usr/local/bin/bitwuzla /usr/local/bin/bitwuzla-smt2

# VS Code terminal friendliness
ENV TERM=xterm-256color \
    COLORTERM=truecolor \
    SHELL=/bin/bash

# Entrypoint + bashrc to enable colorful interactive shells and provide a
# manual fallback for VS Code shell integration.
COPY Docker/scripts/docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

COPY Docker/scripts/root.bashrc /root/.bashrc

# Make the same interactive experience available to the non-root user.
COPY Docker/scripts/root.bashrc /home/coder/.bashrc
RUN printf '%s\n' \
    'if [ -f "${HOME}/.bashrc" ]; then' \
    '  . "${HOME}/.bashrc"' \
    'fi' \
    > /home/coder/.bash_profile && \
    chown -R coder:coder /home/coder

# Set working directory
WORKDIR /workspace

# Default: interactive bash (VS Code shell integration supports bash)
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["/bin/bash", "-l"]

# Record the actual upstream revisions for cross-platform release checks.
COPY --from=iverilog-builder /source-version /usr/local/share/eedigits/iverilog
COPY --from=yosys-builder /source-version /usr/local/share/eedigits/yosys
COPY --from=z3-builder /source-version /usr/local/share/eedigits/z3
COPY --from=bitwuzla-builder /source-version /usr/local/share/eedigits/bitwuzla
COPY --from=cvc5-builder /source-version /usr/local/share/eedigits/cvc5
COPY --from=yices2-builder /source-version /usr/local/share/eedigits/yices2
COPY --from=sby-builder /source-version /usr/local/share/eedigits/sby
COPY --from=verible-downloader /source-version /usr/local/share/eedigits/verible
RUN cp /etc/alpine-release /usr/local/share/eedigits/alpine

# Default user for VS Code devcontainer
USER coder
