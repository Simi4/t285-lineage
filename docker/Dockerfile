# LineageOS 14.1 build environment (based on lineage-gtexslte/build_guide, proven Nov 2023)
FROM ubuntu:20.04
ENV DEBIAN_FRONTEND=noninteractive TZ=Etc/UTC
RUN apt-get update && apt-get -y install bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
    git gnupg gperf imagemagick lib32readline-dev lib32z1-dev libelf-dev liblz4-tool libsdl1.2-dev libssl-dev \
    git-lfs libxml2 libxml2-utils lzop pngcrush rsync schedtool squashfs-tools xsltproc zip unzip zlib1g-dev \
    libncurses5 libncurses5-dev lib32ncurses5-dev openjdk-8-jdk python2 python3 sudo heimdall-flash usbutils \
 && rm -rf /var/lib/apt/lists/*
# Legacy 14.1 build scripts need `python` = python2; repo is run with python3 explicitly
RUN ln -sf /usr/bin/python2.7 /usr/bin/python
# Jack server talks TLSv1 to itself; JDK8 updates disable it
RUN sed -i -E '/^jdk.tls.disabledAlgorithms=/ s/TLSv1(\.1)?, //g' /etc/java-8-openjdk/security/java.security
RUN curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o /usr/local/bin/repo && chmod a+rx /usr/local/bin/repo
ARG UID=1000
ARG GID=1000
RUN groupadd -g $GID builder && useradd -m -u $UID -g $GID -s /bin/bash builder \
 && echo 'builder ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/builder
USER builder
RUN git config --global user.name "Android Build" && git config --global user.email "builder@localhost" \
 && git config --global color.ui false && git lfs install
ENV LC_ALL=C USER=builder USE_CCACHE=1 CCACHE_DIR=/src/.ccache \
    ANDROID_JACK_VM_ARGS="-Dfile.encoding=UTF-8 -XX:+TieredCompilation -Xmx6g"
WORKDIR /src
