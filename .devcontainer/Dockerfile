FROM ubuntu:26.04

ARG PWSH_VERSION=7.4.6
ARG LUALS_VERSION=3.19.2
ARG WOW_API_VERSION=0.22.3
ARG WOWLUA_VERSION=0.13.17
ARG NODE_MAJOR=22

ENV DEBIAN_FRONTEND=noninteractive \
    POWERSHELL_TELEMETRY_OPTOUT=1 \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    WOW_API_ANNOTATIONS_DIR=/opt/wow-api/Annotations/Core

# Base tools, Lua 5.1, locale, sudo, and PowerShell runtime dependencies
RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends \
        ca-certificates \
        curl \
        git \
        gnupg \
        jq \
        libicu78 \
        libssl3t64 \
        libvulkan1 \
        locales \
        lua5.1 \
        mesa-vulkan-drivers \
        ripgrep \
        sudo \
        unzip \
        zlib1g \
    && locale-gen en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8

# Standard non-root devcontainer user (UID/GID 1000)
RUN userdel -r ubuntu 2>/dev/null || true \
    && groupadd --gid 1000 vscode \
    && useradd --uid 1000 --gid 1000 -m -s /bin/bash vscode \
    && echo "vscode ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode

# Node.js 22+ (NodeSource) and GitHub CLI (gh)
RUN install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
        | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && chmod a+r /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
        > /etc/apt/sources.list.d/nodesource.list \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod a+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends \
        gh \
        nodejs \
    && rm -rf /var/lib/apt/lists/*

# PowerShell 7 (pwsh)
RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in \
        amd64) pwsh_arch="x64" ;; \
        arm64) pwsh_arch="arm64" ;; \
        *) echo "Unsupported architecture for PowerShell: $arch" >&2; exit 1 ;; \
    esac; \
    mkdir -p /opt/microsoft/powershell/7; \
    curl -fsSL "https://github.com/PowerShell/PowerShell/releases/download/v${PWSH_VERSION}/powershell-${PWSH_VERSION}-linux-${pwsh_arch}.tar.gz" \
        | tar -xz -C /opt/microsoft/powershell/7; \
    chmod +x /opt/microsoft/powershell/7/pwsh; \
    ln -sf /opt/microsoft/powershell/7/pwsh /usr/local/bin/pwsh

# LuaLS (lua-language-server) + Ketho WoW API annotations
RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in \
        amd64) luals_arch="x64" ;; \
        arm64) luals_arch="arm64" ;; \
        *) echo "Unsupported architecture for LuaLS: $arch" >&2; exit 1 ;; \
    esac; \
    mkdir -p /opt/luals /opt/wow-api; \
    curl -fsSL "https://github.com/LuaLS/lua-language-server/releases/download/${LUALS_VERSION}/lua-language-server-${LUALS_VERSION}-linux-${luals_arch}.tar.gz" \
        | tar -xz -C /opt/luals; \
    chmod -R a+rwX /opt/luals/meta; \
    printf '#!/usr/bin/env bash\nexec /opt/luals/bin/lua-language-server "$@"\n' > /usr/local/bin/lua-language-server; \
    chmod +x /usr/local/bin/lua-language-server; \
    curl -fsSL "https://github.com/Ketho/vscode-wow-api/archive/refs/tags/${WOW_API_VERSION}.tar.gz" \
        | tar -xz --strip-components=1 -C /opt/wow-api "vscode-wow-api-${WOW_API_VERSION}/Annotations/Core"

# wowlua CLI (advisory static checks + headless UI screenshots)
RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in \
        amd64) wowlua_target="x86_64-unknown-linux-gnu" ;; \
        arm64) wowlua_target="aarch64-unknown-linux-gnu" ;; \
        *) echo "Unsupported architecture for wowlua: $arch" >&2; exit 1 ;; \
    esac; \
    mkdir -p /opt/wowlua; \
    curl -fsSL "https://github.com/DomenikIrrgang/wowlua/releases/download/v${WOWLUA_VERSION}/wowlua-v${WOWLUA_VERSION}-${wowlua_target}.tar.gz" \
        | tar -xz --strip-components=1 -C /opt/wowlua; \
    chmod +x /opt/wowlua/wowlua; \
    ln -sf /opt/wowlua/wowlua /usr/local/bin/wowlua
