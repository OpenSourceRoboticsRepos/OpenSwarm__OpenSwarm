# OpenSwarm (IROS 2016) replication image: cross-compiles the e-puck
# (dsPIC30F6014A) firmware with Microchip XC16 v1.33 (free edition, the
# version used in nbproject/configurations.xml) and runs the kernel on the
# MPLAB X v5.50 instruction-set simulator (mdb, "SIM" tool), headless.
#
# Both toolchains are downloaded from Microchip's public download server and
# installed non-interactively (BitRock "--mode unattended"); no license key is
# needed (XC16 runs in Free mode, MPLAB X IDE/mdb is freeware).
#
# Build:
#   docker build --progress=plain -t osrr/openswarm__openswarm:demo .
# Run (builds upstream firmware + demo firmware, reports memory footprint,
# simulates the scheduler/event demo, prints "[demo] RESULT: PASS|FAIL"):
#   docker run --rm --name osrr_openswarm osrr/openswarm__openswarm:demo
# Interactive:
#   docker run --rm -it --name osrr_openswarm osrr/openswarm__openswarm:demo bash
FROM ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture i386 && apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl make procps file xz-utils \
      libc6:i386 libstdc++6:i386 libx11-6:i386 libxext6:i386 libexpat1:i386 \
      libx11-6 libxext6 libxrender1 libxtst6 libxi6 libfreetype6 fontconfig \
    && rm -rf /var/lib/apt/lists/*

# --- XC16 v1.33 (free edition). The BitRock installer finishes the install
# and then dead-locks on exit (futex), so it is run under a timeout and the
# result is verified instead of trusting the exit code.
ARG XC16_URL=https://ww1.microchip.com/downloads/en/DeviceDoc/xc16-v1.33-full-install-linux-installer.run
RUN curl -fsSL -A "Mozilla/5.0" -o /tmp/xc16.run "$XC16_URL" && chmod +x /tmp/xc16.run \
    && (timeout 400 /tmp/xc16.run --mode unattended --netservername localhost \
          --prefix /opt/microchip/xc16/v1.33 || true) \
    && rm -f /tmp/xc16.run \
    && /opt/microchip/xc16/v1.33/bin/xc16-gcc --version | head -1

# --- MPLAB X IDE v5.50 (only for the mdb command-line simulator).
ARG MPLABX_URL=https://ww1.microchip.com/downloads/en/DeviceDoc/MPLABX-v5.50-linux-installer.tar
RUN mkdir -p /tmp/mplabx && cd /tmp/mplabx \
    && curl -fsSL -A "Mozilla/5.0" -o mplabx.tar "$MPLABX_URL" && tar xf mplabx.tar && rm mplabx.tar \
    && (USER=root timeout 900 ./MPLABX-v5.50-linux-installer.sh --nox11 -- \
          --unattendedmodeui none --mode unattended \
          --installdir /opt/microchip/mplabx/v5.50 \
          --ipe 0 --collectInfo 0 --installer-language en \
          --8bitmcu 0 --32bitmcu 0 --othermcu 0 --16bitmcu 1 || true) \
    && cd / && rm -rf /tmp/mplabx \
    && ls /opt/microchip/mplabx/v5.50/mplab_platform/bin/mdb.sh

ENV XC16=/opt/microchip/xc16/v1.33 \
    MDB=/opt/microchip/mplabx/v5.50/mplab_platform/bin/mdb.sh \
    PATH=/opt/microchip/xc16/v1.33/bin:$PATH

COPY . /src
WORKDIR /work
CMD ["/src/docker/run_demo.sh"]
