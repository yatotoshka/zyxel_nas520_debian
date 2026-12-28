FROM debian:trixie@sha256:db311a288aef4e4e0a3c2c1de9a948150774c7a16ac449fc117c899faff8902c

RUN dpkg --add-architecture armhf \
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      build-essential bc bison flex libssl-dev libelf-dev perl python3 \
      gcc-arm-linux-gnueabihf binutils-arm-linux-gnueabihf \
      kmod cpio rsync xz-utils git ca-certificates curl file \
      qemu-system-arm ipxe-qemu device-tree-compiler u-boot-tools \
 && mkdir -p /opt/busybox-armhf \
 && cd /opt \
 && apt-get download busybox-static:armhf \
 && dpkg-deb -x busybox-static_*_armhf.deb /opt/busybox-armhf \
 && rm -f busybox-static_*_armhf.deb \
 && rm -rf /var/lib/apt/lists/*

ENV ARCH=arm \
    CROSS_COMPILE=arm-linux-gnueabihf- \
    BUSYBOX_ARMHF=/opt/busybox-armhf/usr/bin/busybox

WORKDIR /repo
