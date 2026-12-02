## Build helper: fetch tini-static
FROM alpine:3.23 AS fetcher

RUN apk update && \
    apk --no-cache add tini-static

## Runtime image based on Red Hat UBI (OpenShift-ready)
FROM registry.access.redhat.com/ubi9/ubi-minimal:9.7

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

# Copy binary, scripts, and configurations
COPY --chown=1000:0 filebrowser /bin/filebrowser
COPY --chown=1000:0 docker/common/ /
COPY --chown=1000:0 docker/alpine/init.sh /init.sh
COPY --from=fetcher /sbin/tini-static /bin/tini

# Set permissions for OpenShift: group 0 can read/write runtime dirs and files
RUN chmod +x /init.sh /healthcheck.sh /bin/tini && \
    chgrp -R 0 /home/user /config /database /srv /defaults /init.sh /healthcheck.sh /bin/filebrowser && \
    chmod -R g=u /home/user /config /database /srv /defaults

# Define healthcheck script
HEALTHCHECK --start-period=2s --interval=5s --timeout=3s CMD /healthcheck.sh

# Run as non-root (arbitrary UID in OpenShift will be in group 0)
USER 1000:0

VOLUME /srv /config /database

EXPOSE 8080

ENTRYPOINT [ "tini", "--", "/init.sh" ]
