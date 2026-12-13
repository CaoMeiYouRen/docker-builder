ARG NODE_VERSION=24.22.1
# Alpine 固定 3.23（musl 1.2.5）：3.24+ 的 musl 把 pwrite() 改走 pwritev2，在 seccomp 未放行
# pwritev2 的宿主上会被拦成 EPERM（典型是 libseccomp < 2.3.2 的老宿主）。
# EOL 2027-11-01（UTC，到期后 CI 阻断发布），后续方案见 gate/README.md。
ARG ALPINE_VERSION=3.23

# 上游 nodejs/docker-node 自 2026-12 起不再提供 node:*-alpine3.23，node 由发布方的 musl
# 二进制安装（amd64: nodejs.org；arm64: unofficial-builds），两种架构都带 LICENSE。
FROM alpine:${ALPINE_VERSION} AS node-src

ARG NODE_VERSION
ARG TARGETARCH
ARG NODE_DIST_URL=https://nodejs.org/dist
ARG NODE_UNOFFICIAL_DIST_URL=https://unofficial-builds.nodejs.org/download/release

RUN set -eu; \
    case "${TARGETARCH:-$(apk --print-arch)}" in \
        amd64|x86_64) node_arch=x64; dist="${NODE_DIST_URL}" ;; \
        arm64|aarch64) node_arch=arm64; dist="${NODE_UNOFFICIAL_DIST_URL}" ;; \
        *) echo "不支持的架构：${TARGETARCH:-$(apk --print-arch)}" >&2; exit 1 ;; \
    esac; \
    archive="node-v${NODE_VERSION}-linux-${node_arch}-musl.tar.xz"; \
    apk add --no-cache --virtual .node-deps curl xz libstdc++ libgcc libatomic; \
    cd /tmp; \
    curl -fsSLO --compressed --retry 3 --retry-delay 5 --connect-timeout 15 "${dist}/v${NODE_VERSION}/${archive}"; \
    curl -fsSL --compressed --retry 3 --retry-delay 5 --connect-timeout 15 "${dist}/v${NODE_VERSION}/SHASUMS256.txt" -o SHASUMS256.txt; \
    grep " ${archive}\$" SHASUMS256.txt | sha256sum -c -; \
    tar -xJf "${archive}" -C /usr/local --strip-components=1 --no-same-owner; \
    node -v

FROM alpine:${ALPINE_VERSION}

# 门禁：拒绝 Alpine >= 3.24 / musl >= 1.2.6 的基底（本地安装的 node 也会链接这个 musl）
RUN set -eu; \
    alpine=$(cat /etc/alpine-release); \
    musl=$(for f in /lib/ld-musl-*.so.1; do "$f" --version 2>&1; done | sed -n 's/^Version //p' | head -n1); \
    case "$alpine" in 3.2[4-9]*|3.[3-9]*|[4-9]*) echo "门禁失败：Alpine $alpine >= 3.24，musl 的 pwrite 走 pwritev2，老宿主会 EPERM（见 gate/README.md）" >&2; exit 1;; esac; \
    case "$musl" in 1.2.[6-9]*|1.[3-9]*|[2-9]*) echo "门禁失败：musl $musl >= 1.2.6，pwrite 走 pwritev2，老宿主会 EPERM（见 gate/README.md）" >&2; exit 1;; esac; \
    echo "musl-pwrite 基线：Alpine $alpine / musl $musl"

# 官方 node 二进制动态依赖 libstdc++ / libgcc；Node.js 26 起还要 libatomic
# （官方镜像同样装了 libatomic，缺了会在启动时报 libatomic.so.1 not found）
RUN apk add --no-cache libstdc++ libgcc libatomic

COPY --from=node-src /usr/local/bin/node /usr/local/bin/node
COPY --from=node-src /usr/local/LICENSE /usr/local/LICENSE

# 构建期兜底：低于已修复版本直接失败，防止基础镜像回退
RUN node -e "const [M,m,p]=process.versions.node.split('.').map(Number);const ok=(M===22&&(m>23||(m===23&&p>=4)))||(M===24&&(m>22||(m===22&&p>=1)))||(M===26&&(m>12||(m===12&&p>=1)))||M>26;if(!ok){console.error('Node.js '+process.versions.node+' 未包含 2026-10-21 安全修复');process.exit(1)}" \
    && node -v
