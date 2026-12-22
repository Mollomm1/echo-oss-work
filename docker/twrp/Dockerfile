# Build environment for TWRP on the omni/minimal twrp-7.1 branch
FROM ubuntu:18.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openjdk-8-jdk-headless python python3 git-core gnupg flex bison gperf build-essential \
      zip unzip curl zlib1g-dev gcc-multilib g++-multilib libc6-dev-i386 lib32ncurses5-dev \
      lib32z1-dev libxml2-utils xsltproc bc ccache lzma lzop cpio imagemagick rsync \
      libncurses5 libssl-dev schedtool ca-certificates file procps \
    && rm -rf /var/lib/apt/lists/*
ENV LC_ALL=C USER=builder HOME=/tmp/home ANDROID_JACK_VM_ARGS="-Xmx3g -Dfile.encoding=UTF-8"
RUN mkdir -p /tmp/home && chmod 777 /tmp/home
WORKDIR /src
