ARG NODE_VERSION=24.22.1
# Alpine 固定 3.23（musl 1.2.5）：3.24+ 的 musl 把 pwrite() 改走 pwritev2，在 seccomp 未放行
# pwritev2 的宿主上会被拦成 EPERM（典型是 libseccomp < 2.3.2 的老宿主），PHP session /
# SQLite / Node 带 offset 的写入全部失败。EOL 2027-11-01（UTC，到期后 CI 阻断发布），
# 之后的升级路径见 gate/README.md。
ARG ALPINE_VERSION=3.23

FROM alpine:${ALPINE_VERSION}

# 上游 nodejs/docker-node 只发布最近两个 Alpine 版本，2026-12-04 起不再提供 node:*-alpine3.23，
# 因此这里直接以 alpine:3.23 为基底，按发布方的 musl 二进制安装 node：
#   amd64: nodejs.org 官方 musl 构建
#   arm64: Node.js unofficial-builds 的 musl 构建（正式版不提供 arm64 musl）
# 两者都用发布方的 SHASUMS256.txt 校验；取舍见 gate/README.md。
ARG NODE_VERSION
ARG TARGETARCH
ARG NODE_DIST_URL=https://nodejs.org/dist
ARG NODE_UNOFFICIAL_DIST_URL=https://unofficial-builds.nodejs.org/download/release

ENV NODE_VERSION=${NODE_VERSION}

# 门禁：拒绝 Alpine >= 3.24 / musl >= 1.2.6 的基底，防止上游悄悄把浮动 tag 切过去
RUN set -eu; \
    alpine=$(cat /etc/alpine-release); \
    musl=$(for f in /lib/ld-musl-*.so.1; do "$f" --version 2>&1; done | sed -n 's/^Version //p' | head -n1); \
    case "$alpine" in 3.2[4-9]*|3.[3-9]*|[4-9]*) echo "门禁失败：Alpine $alpine >= 3.24，musl 的 pwrite 走 pwritev2，老宿主会 EPERM（见 gate/README.md）" >&2; exit 1;; esac; \
    case "$musl" in 1.2.[6-9]*|1.[3-9]*|[2-9]*) echo "门禁失败：musl $musl >= 1.2.6，pwrite 走 pwritev2，老宿主会 EPERM（见 gate/README.md）" >&2; exit 1;; esac; \
    echo "musl-pwrite 基线：Alpine $alpine / musl $musl"

# 与官方 node 镜像对齐：node 用户（uid/gid 1000） + node 的运行期依赖
RUN addgroup -g 1000 node \
    && adduser -u 1000 -G node -s /bin/sh -D node \
    && apk add --no-cache libstdc++ libgcc libatomic \
    && apk upgrade --no-cache

# 与官方 node 镜像一致：只保留当前架构的 OpenSSL 头文件（约省 30MB）
RUN set -eu; \
    case "${TARGETARCH:-$(apk --print-arch)}" in \
        amd64|x86_64) node_arch=x64; openssl_arch=linux-x86_64; dist="${NODE_DIST_URL}" ;; \
        arm64|aarch64) node_arch=arm64; openssl_arch=linux-aarch64; dist="${NODE_UNOFFICIAL_DIST_URL}" ;; \
        *) echo "不支持的架构：${TARGETARCH:-$(apk --print-arch)}" >&2; exit 1 ;; \
    esac; \
    archive="node-v${NODE_VERSION}-linux-${node_arch}-musl.tar.xz"; \
    apk add --no-cache --virtual .node-deps curl xz; \
    cd /tmp; \
    curl -fsSLO --compressed --retry 3 --retry-delay 5 --connect-timeout 15 "${dist}/v${NODE_VERSION}/${archive}"; \
    curl -fsSL --compressed --retry 3 --retry-delay 5 --connect-timeout 15 "${dist}/v${NODE_VERSION}/SHASUMS256.txt" -o SHASUMS256.txt; \
    grep " ${archive}\$" SHASUMS256.txt | sha256sum -c -; \
    tar -xJf "${archive}" -C /usr/local --strip-components=1 --no-same-owner; \
    ln -s /usr/local/bin/node /usr/local/bin/nodejs; \
    find /usr/local/include/node/openssl/archs -mindepth 1 -maxdepth 1 ! -name "${openssl_arch}" -exec rm -rf {} +; \
    rm -f "${archive}" SHASUMS256.txt; \
    apk del .node-deps; \
    node -v && npm -v

# 安全基线：2026-10-21 Node.js 安全公告（含 CVE-2026-111497）
# musl 二进制静态链接 OpenSSL/brotli/c-ares，不依赖 Alpine 的 nodejs/brotli-libs 包
RUN node -e "const [M,m,p]=process.versions.node.split('.').map(Number);const ok=(M===22&&(m>23||(m===23&&p>=4)))||(M===24&&(m>22||(m===22&&p>=1)))||(M===26&&(m>12||(m===12&&p>=1)))||M>26;if(!ok){console.error('Node.js '+process.versions.node+' 未包含 2026-10-21 安全修复');process.exit(1)}" \
    && apk add --no-cache --update git \
    && node -v && npm -v && git --version \
    && npm i -g pnpm@11 \
    && pnpm -v \
    && npm cache clean --force \
    && rm -rf /tmp/* /var/cache/apk/*

COPY docker-entrypoint.sh /usr/local/bin/
ENTRYPOINT ["docker-entrypoint.sh"]

CMD [ "node" ]
