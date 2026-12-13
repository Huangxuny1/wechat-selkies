#!/bin/bash

HOME="${HOME:-/config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
WECOM_PREFIX="${XDG_DATA_HOME}/wecom/prefix"
WINESERVER_BIN="/opt/apps/com.qq.wecom.spark/files/wine/bin/wineserver"

# Stop optional hook API forwarder if running
SOCAT_PID_FILE="/tmp/wecom-hook-socat.pid"
if [ -f "$SOCAT_PID_FILE" ]; then
    socat_pid="$(cat "$SOCAT_PID_FILE" 2>/dev/null || true)"
    if [ -n "$socat_pid" ]; then
        kill "$socat_pid" 2>/dev/null || true
    fi
    rm -f "$SOCAT_PID_FILE"
fi

# Cleanly terminate Wine session for the user prefix
if [ -x "$WINESERVER_BIN" ] && [ -f "$WECOM_PREFIX/system.reg" ]; then
    WINEPREFIX="$WECOM_PREFIX" "$WINESERVER_BIN" -k >/dev/null 2>&1 || true
    timeout 10 env WINEPREFIX="$WECOM_PREFIX" "$WINESERVER_BIN" -w >/dev/null 2>&1 || true
fi

if pgrep -fi 'WXWork\.exe|titlebar-managed\.exe' >/dev/null 2>&1; then
    pkill -15 -fi 'WXWork\.exe|titlebar-managed\.exe' 2>/dev/null || true
    sleep 3
    if pgrep -fi 'WXWork\.exe|titlebar-managed\.exe' >/dev/null 2>&1; then
        pkill -9 -fi 'WXWork\.exe|titlebar-managed\.exe' 2>/dev/null || true
    fi
fi
