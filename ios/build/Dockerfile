# Theos build environment for the iPad panel app (iPad mini 1: armv7, iOS 8.4.1).
# Toolchain: L1ghtmann's Linux iOS toolchain (clang + ld64). SDKs: 9.3/10.3/12.4 (12.4's .tbd v3 stubs still list armv7 and link with modern ld64; 9.3's v1 stubs don't).
#   docker build -t panel-theos stacks/panel/ios/build
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive THEOS=/opt/theos
RUN apt-get update && apt-get install -y --no-install-recommends \
      git make perl fakeroot rsync curl ca-certificates xz-utils zip unzip libplist-utils \
      libncurses6 libxml2 zstd openssh-client python3 \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --recursive --shallow-submodules https://github.com/theos/theos.git $THEOS
RUN mkdir -p $THEOS/toolchain \
    && curl -fsSL https://github.com/L1ghtmann/llvm-project/releases/download/test-210562a/iOSToolchain-x86_64.tar.xz \
       | tar -xJ -C $THEOS/toolchain
RUN curl -fsSL https://github.com/theos/sdks/archive/refs/heads/master.tar.gz \
       | tar -xz -C $THEOS/sdks --strip-components=1 --wildcards 'sdks-master/iPhoneOS9.3.sdk/*' 'sdks-master/iPhoneOS10.3.sdk/*' 'sdks-master/iPhoneOS12.4.sdk/*'
RUN ls $THEOS/sdks $THEOS/toolchain/linux/iphone/bin | head -40
WORKDIR /src
