# WeCom (Enterprise WeChat) 5.0.13.8035 via pujx233/wecom-linux (bundled Wine 11.20)
# on Selkies WebRTC (linux/amd64 only)
FROM ghcr.io/linuxserver/baseimage-selkies:ubuntunoble

# Metadata labels
LABEL org.opencontainers.image.title="WeCom Selkies"
LABEL org.opencontainers.image.description="WeCom 5.0.13.8035 (bundled Wine 11.20) in a browser via Selkies WebRTC with optional runtime hook support (amd64)"
LABEL org.opencontainers.image.source="https://github.com/nickrunning/wechat-selkies"
LABEL org.opencontainers.image.licenses="MIT"

ARG TARGETPLATFORM
ARG BUILDPLATFORM
ARG INSTALL_PCMANFM=true
ARG DEBIAN_FRONTEND=noninteractive

ARG WECOM_DEB_URL="https://github.com/pujx233/wecom-linux/releases/download/v5.0.13.8035-8-rc12/com.qq.wecom.spark_5.0.13.8035-8.rc12_amd64.deb"
ARG WECOM_DEB_SHA256="ddab69636a81872fe89a072f3b0ca1c812297b07965b4cd7ff8c2a1a1d864224"

# Bundled Wine 11.20 WoW64 runtime requires linux/amd64
RUN case "${TARGETPLATFORM:-linux/amd64}" in \
        "linux/amd64") echo "Building WeCom-Selkies (5.0.13.8035 / Wine 11.20) on ${BUILDPLATFORM:-unknown}, targeting linux/amd64" ;; \
        *) echo "Unsupported platform: ${TARGETPLATFORM}. WeCom image only supports linux/amd64." >&2; exit 1 ;; \
    esac

# Base desktop utilities, X11 compositor, Chinese locale/fonts, graphics/audio libs, tray, and socat
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        locales \
        inotify-tools \
        picom \
        stalonetray \
        xdg-utils \
        xdg-user-dirs \
        xdotool \
        socat \
        fonts-noto-cjk \
        fonts-wqy-zenhei \
        fonts-wqy-microhei \
        libgl1 \
        libegl1 \
        libvulkan1 \
        libv4l-0t64 \
        libcups2t64 \
        libkrb5-3 \
        libgssapi-krb5-2 \
        gstreamer1.0-plugins-base \
        gstreamer1.0-plugins-good && \
    localedef -i zh_CN -f UTF-8 zh_CN.UTF-8 && \
    if [ "$INSTALL_PCMANFM" = "true" ]; then \
        apt-get install -y --no-install-recommends pcmanfm; \
    fi

# Download, verify, and install pujx233/wecom-linux (WeCom 5.0.13.8035 + private Wine 11.20)
RUN curl -fsSL --connect-timeout 30 --max-time 600 --retry 3 --retry-delay 10 --retry-connrefused \
        -o /tmp/wecom.deb "$WECOM_DEB_URL" && \
    if [ -n "$WECOM_DEB_SHA256" ]; then \
        echo "$WECOM_DEB_SHA256  /tmp/wecom.deb" | sha256sum -c -; \
    fi && \
    apt-get update && \
    apt-get install -y --no-install-recommends /tmp/wecom.deb && \
    rm -f /tmp/wecom.deb && \
    apt-get autoremove -y && \
    apt-get clean && \
    rm -rf \
        /config/.cache \
        /var/lib/apt/lists/* \
        /var/tmp/* \
        /tmp/*

# Route launch.sh through our thin wrapper so optional runtime /config/hook injection
# can intercept the final WXWork.exe launch without breaking default startup, and disable
# interactive Wine Mono/Gecko installer prompts in container environments
RUN launcher="/opt/apps/com.qq.wecom.spark/files/launch.sh" && \
    cp "$launcher" "${launcher}.orig" && \
    sed -i 's|exec bash "\$root/template/wecom-compat/scripts/launch-wecom\.sh"|exec bash /scripts/wecom/wecom-launch-hook.sh|' "$launcher" && \
    grep -q '/scripts/wecom/wecom-launch-hook.sh' "$launcher" && \
    overrides_file="/opt/apps/com.qq.wecom.spark/files/template/wecom-compat/configs/dll-overrides.txt" && \
    if [ -f "$overrides_file" ] && ! grep -q 'mscoree' "$overrides_file"; then \
        sed -i 's/$/;mscoree,mshtml=d/' "$overrides_file"; \
    fi

# Configure Openbox dock mode for stalonetray
RUN sed -i '/<dock>/,/<\/dock>/s/<noStrut>no<\/noStrut>/<noStrut>yes<\/noStrut>/' /etc/xdg/openbox/rc.xml

# Update Selkies web UI favicon if WeCom PNG icon is available
RUN wecom_icon="$(find /usr/share/icons/hicolor /opt/apps/com.qq.wecom.spark -type f -name 'com.qq.wecom.spark*.png' 2>/dev/null | head -n 1 || true)" && \
    if [ -n "$wecom_icon" ] && [ -d /usr/share/selkies/www ]; then \
        cp "$wecom_icon" /usr/share/selkies/www/icon.png; \
    fi

# Default runtime configuration
ENV TITLE="WeCom-Selkies"
ENV TZ="Asia/Shanghai"
ENV LANG="zh_CN.UTF-8" \
    LANGUAGE="zh_CN:zh" \
    LC_ALL="zh_CN.UTF-8"
ENV AUTO_START_WECOM="true"
ENV WECOM_DPI=""
ENV WINE_NATIVE_FILE_DIALOGS="0"
ENV WINE_NATIVE_FILE_MANAGER="0"
ENV ENABLE_WECOM_HOOK="false"
ENV WECOM_HOOK_DIR="/config/hook"
ENV WECOM_HOOK_API_PORT="8989"
ENV WECOM_HOOK_MSG_PORT="9000"
ENV WECOM_HOOK_KEY=""
ENV WECOM_HOOK_EXPOSE_PORT=""
ENV ENABLE_WECOM_NIGHTLY_RESTART="false"
ENV WECOM_NIGHTLY_STOP_TIME="23:30"
ENV WECOM_NIGHTLY_START_TIME="01:30"

COPY root/ /
RUN chmod +x /scripts/*.sh /scripts/wecom/*.sh
