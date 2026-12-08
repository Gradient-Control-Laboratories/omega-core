# Pre-baked Cloud Build CI toolchain image for omega-core (toolchains only; no compiled omega-core outputs).
# Keep Go and wasm-bindgen versions aligned with go.mod and internal/rust/wgpu-web/Cargo.lock
# (enforced by tool/cloudbuild_test.go).
FROM golang:1.26.4-bookworm

ARG PROTOC_VERSION=35.0
ARG PROTOC_SHA256=a45cda0989c17dd950db55f6fbe1e5814c50fda08e87aa422980ac1f89dddbbc
ARG WASM_BINDGEN_VERSION=0.2.129

ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PROTOC=/usr/local/bin/protoc \
    PATH=/usr/local/cargo/bin:$PATH

RUN apt-get update && apt-get install -y --no-install-recommends \
      apt-transport-https \
      build-essential \
      ca-certificates \
      cmake \
      curl \
      g++ \
      git \
      gnupg \
      libvulkan1 \
      mesa-vulkan-drivers \
      pkg-config \
      python3 \
      unzip \
      zstd \
    && curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
      | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
      > /etc/apt/sources.list.d/google-cloud-sdk.list \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
      | gpg --dearmor -o /usr/share/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" \
      > /etc/apt/sources.list.d/nodesource.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends google-cloud-cli nodejs \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/protoc.zip \
      "https://github.com/protocolbuffers/protobuf/releases/download/v${PROTOC_VERSION}/protoc-${PROTOC_VERSION}-linux-x86_64.zip" \
    && echo "${PROTOC_SHA256}  /tmp/protoc.zip" | sha256sum -c - \
    && unzip -q /tmp/protoc.zip -d /usr/local bin/protoc 'include/*' \
    && chmod +x /usr/local/bin/protoc \
    && rm -f /tmp/protoc.zip

RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
      | sh -s -- -y --profile minimal --no-modify-path \
    && rustup target add wasm32-unknown-unknown \
    && cargo install --locked wasm-bindgen-cli --version "${WASM_BINDGEN_VERSION}" \
    && cp /usr/local/cargo/bin/wasm-bindgen /usr/local/bin/wasm-bindgen \
    && rm -rf /usr/local/cargo/registry /usr/local/cargo/git
