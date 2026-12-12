FROM debian:trixie-slim

# Сборка mpv + FFmpeg с аппаратным декодированием через V4L2 Request API
# (hwaccel v4l2request в FFmpeg, hwdec v4l2request в mpv).
# Базовый образ — debian:trixie-slim: на arm64-раннере контейнер собирается
# нативно (без эмуляции) и это ровно та же дистрибуция, что и наш образ
# Armbian, поэтому бинарники совместимы по ABI.

ARG FFMPEG_VERSION=8.1.1
ARG FFMPEG_SHA256=b6863adde98898f42602017462871b5f6333e65aec803fdd7a6308639c52edf3
ARG MPV_VERSION=0.41.0
ARG MPV_SHA256=ee21092a5ee427353392360929dc64645c54479aefdb5babc5cfbb5fad626209
ARG PREFIX=/opt/mpv-hwaccel

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates curl git patch pkg-config python3 \
        xz-utils zlib1g-dev libssl-dev meson ninja-build \
        libplacebo-dev libass-dev libfreetype-dev libharfbuzz-dev \
        libdrm-dev libudev-dev libdisplay-info-dev \
        libx11-dev libxext-dev libxfixes-dev libxrandr-dev libxrender-dev \
        libxi-dev libxcb1-dev libxfixes-dev libxss-dev libxpresent-dev \
        libwayland-dev wayland-protocols libxkbcommon-dev \
        libpulse-dev liblcms2-dev \
        libvulkan-dev libegl-dev libgbm-dev libgl-dev \
        libjpeg-dev libgumbo-dev libasound2-dev \
    && rm -rf /var/lib/apt/lists/*

COPY patches /patches
COPY uapi-overlay /uapi-overlay
COPY bundle-libs.sh /bundle-libs.sh

WORKDIR /src

# --- FFmpeg 8.1.1 с hwaccel v4l2request ------------------------------------
RUN set -eux; \
    cd /src; \
    curl -fsSLO "https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz"; \
    echo "$FFMPEG_SHA256  ffmpeg-$FFMPEG_VERSION.tar.xz" | sha256sum -c -; \
    tar xf "ffmpeg-$FFMPEG_VERSION.tar.xz"; \
    cd "ffmpeg-$FFMPEG_VERSION"; \
    for p in /patches/ffmpeg/*.patch; do patch -p1 -f < "$p"; done; \
    cp -a /uapi-overlay .; \
    ./configure \
        --prefix="$PREFIX" --pkgconfigdir="$PREFIX/lib/pkgconfig" \
        --disable-static --enable-shared \
        --disable-doc --disable-htmlpages --disable-manpages \
        --disable-podpages --disable-txtpages \
        --enable-gpl --enable-version3 --enable-pthreads --enable-pic \
        --disable-autodetect --enable-zlib --enable-openssl \
        --enable-libdrm --enable-libudev \
        --enable-v4l2_m2m --enable-v4l2-request \
        --enable-rpath \
        --extra-cflags="-I$PWD/uapi-overlay"; \
    make -j"$(nproc)"; \
    make install; \
    test -f "$PREFIX/lib/pkgconfig/libavcodec.pc" || \
        { echo "нет libavcodec.pc в $PREFIX/lib/pkgconfig"; find "$PREFIX" -name "*.pc"; exit 1; }; \
    PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig" pkg-config --modversion libavcodec; \
    rm -rf "/src/ffmpeg-$FFMPEG_VERSION"

# --- mpv 0.41.0 с hwdec v4l2request ----------------------------------------
RUN set -eux; \
    cd /src; \
    curl -fsSL -o "mpv-$MPV_VERSION.tar.gz" \
        "https://github.com/mpv-player/mpv/archive/refs/tags/v$MPV_VERSION.tar.gz"; \
    echo "$MPV_SHA256  mpv-$MPV_VERSION.tar.gz" | sha256sum -c -; \
    tar xf "mpv-$MPV_VERSION.tar.gz"; \
    cd "mpv-$MPV_VERSION"; \
    patch -p1 -f < /patches/mpv/0001-mpv-v4l2request.patch; \
    PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig" \
    meson setup build \
        --prefix="$PREFIX" --libdir=lib --buildtype=release \
        -Dv4l2request=enabled -Ddrm=enabled -Dx11=enabled -Dwayland=enabled \
        -Dvulkan=enabled -Dlibmpv=false -Dcplayer=true \
        -Dlua=disabled -Djavascript=disabled -Duchardet=disabled \
        -Dlibarchive=disabled -Dbuild-date=false -Dmanpage-build=disabled \
        -Dhtml-build=disabled -Dpdf-build=disabled \
        -Dc_link_args="-Wl,-rpath,$PREFIX/lib" || \
        { echo "=== meson не настроился, лог: ==="; cat build/meson-logs/meson-logs.txt; exit 1; }; \
    ninja -C build; \
    ninja -C build install; \
    rm -rf "/src/mpv-$MPV_VERSION"

# --- самодостаточный каталог + проверка ------------------------------------
RUN set -eux; \
    chmod +x /bundle-libs.sh; \
    PREFIX="$PREFIX" /bundle-libs.sh; \
    "$PREFIX/bin/mpv" --hwdec=help | grep -i v4l2request; \
    "$PREFIX/bin/ffmpeg" -hide_banner -hwaccels | grep -i v4l2request
