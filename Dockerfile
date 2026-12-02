# syntax=docker/dockerfile:1

## Build the frontend assets (embedded into the Go binary)
FROM --platform=$BUILDPLATFORM registry.access.redhat.com/ubi9/nodejs-24:1 AS frontend

USER 0
WORKDIR /src/frontend

COPY frontend/package.json frontend/pnpm-lock.yaml ./
RUN npm install --global --no-audit --no-fund pnpm@10.33.4 && \
    pnpm install --frozen-lockfile

COPY frontend/ ./
RUN pnpm run build

## Build the Go binary
FROM --platform=$BUILDPLATFORM registry.access.redhat.com/ubi9/go-toolset:1.26 AS builder

USER 0
WORKDIR /src
ENV CGO_ENABLED=0

COPY go.mod go.sum ./
RUN go mod download

COPY . .
COPY --from=frontend /src/frontend/dist ./frontend/dist

ARG FB_VERSION=dev
ARG FB_COMMIT_SHA=unknown

RUN GOOS=linux GOARCH=amd64 go build -trimpath \
      -ldflags="-s -w -X github.com/filebrowser/filebrowser/v2/version.Version=${FB_VERSION} -X github.com/filebrowser/filebrowser/v2/version.CommitSHA=${FB_COMMIT_SHA}" \
      -o /out/filebrowser .

## Fetch a statically linked tini for amd64
FROM --platform=$BUILDPLATFORM registry.access.redhat.com/ubi9/ubi:9.7 AS tini

ARG TINI_VERSION=0.19.0

RUN set -eux; \
    curl -fsSL -o /tmp/tini \
      "https://github.com/krallin/tini/releases/download/v${TINI_VERSION}/tini-static-amd64"; \
    echo "c5b0666b4cb676901f90dfcb37106783c5fe2077b04590973b885950611b30ee  /tmp/tini" | sha256sum -c -; \
    install -m 0755 /tmp/tini /tini

## Runtime image based on Red Hat UBI (OpenShift-ready)
FROM --platform=linux/amd64 registry.access.redhat.com/ubi9/ubi-minimal:9.7

ENV UID=1000
ENV HOME=/home/user

# Install runtime dependencies
RUN microdnf install -y --setopt=install_weak_deps=0 \
      ca-certificates \
      mailcap \
      jq \
      wget \
      shadow-utils && \
    microdnf clean all

# Create non-root user in root group for OpenShift arbitrary UID support
RUN useradd -u "${UID}" -g 0 -M -d "${HOME}" -s /sbin/nologin user && \
    mkdir -p "${HOME}" /config /database /srv

# Copy binary, tini, scripts, and configurations
COPY --chown=1000:0 --from=builder /out/filebrowser /bin/filebrowser
COPY --chown=1000:0 --from=tini /tini /bin/tini
COPY --chown=1000:0 docker/common/ /
COPY --chown=1000:0 docker/alpine/init.sh /init.sh

# Set permissions for OpenShift: group 0 can read/write runtime dirs and files
RUN chmod +x /init.sh /healthcheck.sh /bin/tini /bin/filebrowser && \
    chgrp -R 0 /home/user /config /database /srv /defaults /init.sh /healthcheck.sh /bin/filebrowser && \
    chmod -R g=u /home/user /config /database /srv /defaults

# Define healthcheck script
HEALTHCHECK --start-period=2s --interval=5s --timeout=3s CMD /healthcheck.sh

# Run as non-root (arbitrary UID in OpenShift will be in group 0)
USER 1000:0

VOLUME /srv /config /database

EXPOSE 8080

ENTRYPOINT [ "/bin/tini", "--", "/init.sh" ]
