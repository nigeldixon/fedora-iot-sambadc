# Global build argument, available to all FROM instructions below.
# Set it to localhost/fedora-iot-base:latest to test a local base build.
ARG BASE_IMAGE=ghcr.io/nigeldixon/fedora-iot-base:latest

# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Base Image
FROM ${BASE_IMAGE}

### MODIFICATIONS
## The build script installs Samba AD DC packages and copies system_files/ into /
## the image. See build_files/build.sh for details.
## Provisioning happens on the running machine, not during the image build.

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh

### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
