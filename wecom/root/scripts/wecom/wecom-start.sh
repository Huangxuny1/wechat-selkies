#!/bin/bash
set -e

# Selkies baseimage preloads joystick/fake-udev interposers that can interfere with Wine.
unset LD_PRELOAD

export HOME="${HOME:-/config}"
export USER="${USER:-$(id -un)}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export LANG="${LANG:-zh_CN.UTF-8}"
export LANGUAGE="${LANGUAGE:-zh_CN:zh}"
export LC_ALL="${LC_ALL:-zh_CN.UTF-8}"
export WINEDEBUG="${WINEDEBUG:--all}"
# Suppress interactive Wine Mono/Gecko installer dialogs during headless prefix setup
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=d}"

# Default to Wine file dialogs in lightweight Openbox container (no GNOME/KDE portal daemon)
export WINE_NATIVE_FILE_DIALOGS="${WINE_NATIVE_FILE_DIALOGS:-0}"
export WINE_NATIVE_FILE_MANAGER="${WINE_NATIVE_FILE_MANAGER:-0}"

# Disable shared PE read-only caching when runtime hook injection is enabled
if [ "${ENABLE_WECOM_HOOK:-false}" = "true" ]; then
    export WECOM_SHARED_PE_IMAGE=0
fi

# Pass through WECOM_DPI only if explicitly configured
if [ -n "${WECOM_DPI:-}" ]; then
    export WECOM_DPI
else
    unset WECOM_DPI
fi

# Use a container-local 0700 runtime dir so sockets/lockfiles never fail on bind mounts
export XDG_RUNTIME_DIR="/tmp/runtime-wecom-$(id -u)"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

mkdir -p "$HOME/Desktop" "$HOME/Downloads" "$HOME/Documents" "$XDG_DATA_HOME/wecom"

WECOM_START="/opt/apps/com.qq.wecom.spark/files/start.sh"
if [ ! -x "$WECOM_START" ]; then
    echo "WeCom launcher not found: $WECOM_START" >&2
    exit 1
fi

exec "$WECOM_START" "$@"
