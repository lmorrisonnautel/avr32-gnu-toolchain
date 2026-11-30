# syntax=docker/dockerfile:1

# Fetch sources on a current image. Debian 8 cannot validate modern HTTPS.
FROM debian:bookworm-slim AS sources
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /sources
COPY sources.list /sources/sources.list
COPY scripts/download-sources.sh /sources/download-sources.sh
RUN chmod +x /sources/download-sources.sh && /sources/download-sources.sh

# GCC 4.4.7 and Binutils 2.23.1 are built on Debian 8, whose host compiler
# and glibc match the era of the Atmel release. Apt archives remain available
# from the debian/eol image.
FROM debian/eol:jessie AS build
ENV DEBIAN_FRONTEND=noninteractive
RUN printf 'Acquire::Check-Valid-Until "false";\n' > /etc/apt/apt.conf.d/99no-check-valid-until \
    && apt-get update \
    && apt-get install -y --force-yes \
        build-essential \
        perl \
        m4 \
        gawk \
        bison \
        flex \
        help2man \
        zlib1g-dev \
        patch \
        bzip2 \
        xz-utils \
        file \
        unzip \
    && rm -rf /var/lib/apt/lists/*
COPY --from=sources /sources /sources
COPY scripts/build-toolchain.sh /sources/build-toolchain.sh
RUN chmod +x /sources/build-toolchain.sh && /sources/build-toolchain.sh

FROM debian:bookworm-slim
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends make libstdc++6 zlib1g \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /opt/avr32 /opt/avr32
ENV PATH="/opt/avr32/bin:${PATH}"
WORKDIR /src
COPY scripts/smoke.sh /tmp/smoke.sh
RUN chmod +x /tmp/smoke.sh && /tmp/smoke.sh && rm -f /tmp/smoke.sh
LABEL org.opencontainers.image.title="AVR32 GNU toolchain" \
      org.opencontainers.image.description="Bare-metal UC3 rebuild of Atmel AVR32 GNU Toolchain 3.4.3.820" \
      org.opencontainers.image.source="https://github.com/lmorrisonnautel/avr32-gnu-toolchain" \
      org.opencontainers.image.licenses="MIT"
CMD ["avr32-gcc", "--version"]
