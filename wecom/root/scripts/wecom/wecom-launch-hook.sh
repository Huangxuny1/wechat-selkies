#!/bin/bash
# Thin launch wrapper invoked by /opt/apps/com.qq.wecom.spark/files/launch.sh.
# - Default (ENABLE_WECOM_HOOK != true): delegates directly to upstream launch-wecom.sh.
# - Hook mode (ENABLE_WECOM_HOOK=true and inject_tool.exe + wxwork_hook.dll present):
#   preserves all prefix/DPI/titlebar preparations from upstream, then launches WXWork.exe
#   via inject_tool.exe to inject wxwork_hook.dll at startup.
set -euo pipefail

UPSTREAM_SCRIPT="/opt/apps/com.qq.wecom.spark/files/template/wecom-compat/scripts/launch-wecom.sh"

# Delegate directly to upstream launcher when hook mode is disabled or when
# reactivating an already-running WeCom desktop session.
if [[ "${ENABLE_WECOM_HOOK:-false}" != "true" || "${WECOM_REUSE_DESKTOP:-0}" == "1" ]]; then
    exec bash "$UPSTREAM_SCRIPT" "$@"
fi

HOOK_DIR="${WECOM_HOOK_DIR:-/config/hook}"
INJECTOR_UNIX="${HOOK_DIR}/inject_tool.exe"
HOOK_DLL_UNIX="${HOOK_DIR}/wxwork_hook.dll"

if [[ ! -f "$INJECTOR_UNIX" || ! -f "$HOOK_DLL_UNIX" ]]; then
    printf '[wecom-hook] ENABLE_WECOM_HOOK=true but %s or %s is missing; falling back to normal launch.\n' \
        "$INJECTOR_UNIX" "$HOOK_DLL_UNIX" >&2
    exec bash "$UPSTREAM_SCRIPT" "$@"
fi

: "${WECOM_PREFIX:?Set WECOM_PREFIX to the intended WeCom prefix}"
WECOM_PREFIX="$(cd -- "$WECOM_PREFIX" && pwd -P)"
script_dir="$(cd -- "$(dirname -- "$UPSTREAM_SCRIPT")" && pwd)"
wecom_locale=$(python3 "$script_dir/select-locale.py")
unset LC_ALL
export LANG="$wecom_locale" LC_CTYPE="$wecom_locale" LC_MESSAGES="$wecom_locale"

# Disable read-only shared PE image caching so MinHook can patch WXWork.exe code pages cleanly.
export WECOM_SHARED_PE_IMAGE=0

app="$WECOM_PREFIX/drive_c/Program Files (x86)/WXWork/WXWork.exe"
test -f "$WECOM_PREFIX/system.reg"
test -f "$app"

overrides="$(cat "$script_dir/../configs/dll-overrides.txt")"
cd -- "$(dirname -- "$app")"

wine_env=(env -u LC_ALL -u WINEARCH -u WINESERVER -u WINELOADER -u WINELOADERNOEXEC -u WINEDLLPATH
    -u WINESERVERSOCKET
    WINEPREFIX="$WECOM_PREFIX" WINEDLLOVERRIDES="$overrides" WINEDEBUG="${WINEDEBUG:--all}"
    WECOM_SHARED_PE_IMAGE=0)
wine_bin="${WECOM_WINE_BIN:-/opt/apps/com.qq.wecom.spark/files/wine/bin/wine}"
test -x "$wine_bin"
if [[ -n "${WECOM_WINESERVER:-}" ]]; then
    test -x "$WECOM_WINESERVER"
    wine_env+=(WINESERVER="$WECOM_WINESERVER")
fi

if [[ "${WECOM_STARTUP_PREPARED:-0}" != 1 && -f "$script_dir/prepare-startup.py" ]] &&
    command -v python3 >/dev/null; then
    python3 "$script_dir/prepare-startup.py" --prefix "$WECOM_PREFIX" \
        >>"$WECOM_PREFIX/wecom-startup.log" 2>&1
fi

if [[ "${WECOM_EMBEDDED_UI_DPI_FIX:-0}" == 1 ]]; then
    image_options='HKLM\Software\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
    for image in WeMail.exe FlutterPlugins.exe; do
        "${wine_env[@]}" "$wine_bin" reg add "$image_options\\$image" /v dpiAwareness /t REG_DWORD /d 1 /f /reg:32
    done
    meeting_options="$image_options\\wwmapp.exe"
    if [[ "${WECOM_WINE_INITIAL_THREAD_DPI:-0}" == 1 ]]; then
        "${wine_env[@]}" "$wine_bin" reg add "$meeting_options" \
            /v wineInitialThreadDpiAwareness /t REG_DWORD /d 3 /f /reg:32
        if old_dpi=$("${wine_env[@]}" "$wine_bin" reg query "$meeting_options" /v dpiAwareness /reg:32 2>/dev/null) &&
            [[ "$old_dpi" =~ REG_DWORD[[:blank:]]+0x0[[:space:]]*$ ]]; then
            "${wine_env[@]}" "$wine_bin" reg delete "$meeting_options" /v dpiAwareness /f /reg:32 ||
                ! "${wine_env[@]}" "$wine_bin" reg query "$meeting_options" /v dpiAwareness /reg:32 >/dev/null 2>&1
        fi
    else
        "${wine_env[@]}" "$wine_bin" reg add "$meeting_options" /v dpiAwareness /t REG_DWORD /d 0 /f /reg:32
    fi
fi

if [[ "${WECOM_TITLEBAR_FIX:-1}" != 0 ]]; then
    test -f "$script_dir/titlebar-managed.exe"
    tray_geometry=""
    if [[ "${WINE_X11_OWNED_FRAME:-0}" != 1 && -f "$script_dir/tray-geometry.py" ]] && command -v python3 >/dev/null; then
        tray_geometry="$(python3 "$script_dir/tray-geometry.py" 2>>"$WECOM_PREFIX/wecom-titlebar.log")"
    fi
    "${wine_env[@]}" WECOM_TRAY_GEOMETRY="$tray_geometry" "$wine_bin" "$script_dir/titlebar-managed.exe" -watch \
        </dev/null >>"$WECOM_PREFIX/wecom-titlebar.log" 2>&1 &
fi

API_PORT="${WECOM_HOOK_API_PORT:-8989}"
MSG_PORT="${WECOM_HOOK_MSG_PORT:-9000}"

# Optional TCP forwarder when external containers/hosts need to reach wxwork_hook.dll's 127.0.0.1 listener.
SOCAT_PID_FILE="/tmp/wecom-hook-socat.pid"
if [[ -f "$SOCAT_PID_FILE" ]]; then
    old_pid="$(cat "$SOCAT_PID_FILE" 2>/dev/null || true)"
    if [[ -n "$old_pid" ]]; then
        kill "$old_pid" 2>/dev/null || true
    fi
    rm -f "$SOCAT_PID_FILE"
fi
if [[ "${WECOM_HOOK_EXPOSE_PORT:-}" =~ ^[0-9]+$ ]] && command -v socat >/dev/null 2>&1; then
    if [[ "$WECOM_HOOK_EXPOSE_PORT" != "$API_PORT" ]]; then
        socat "TCP-LISTEN:${WECOM_HOOK_EXPOSE_PORT},bind=0.0.0.0,fork,reuseaddr" "TCP:127.0.0.1:${API_PORT}" \
            >/dev/null 2>&1 &
        echo $! > "$SOCAT_PID_FILE"
        printf '[wecom-hook] Forwarding 0.0.0.0:%s -> 127.0.0.1:%s\n' "$WECOM_HOOK_EXPOSE_PORT" "$API_PORT"
    else
        printf '[wecom-hook] Ignoring WECOM_HOOK_EXPOSE_PORT=%s (must differ from WECOM_HOOK_API_PORT=%s).\n' \
            "$WECOM_HOOK_EXPOSE_PORT" "$API_PORT" >&2
    fi
fi

# Ensure HKCU\Software\Tencent\WXWork\InstallPath is set so inject_tool.exe's
# FindWXWorkExe() resolves "C:\Program Files (x86)\WXWork\WXWork.exe" cleanly
# without space-quoting ambiguity through explorer.exe /desktop.
"${wine_env[@]}" "$wine_bin" reg add 'HKCU\Software\Tencent\WXWork' \
    /v InstallPath /t REG_SZ /d 'C:\Program Files (x86)\WXWork' /f /reg:32 >/dev/null 2>&1 || true

INJECTOR_REAL="$(realpath "$INJECTOR_UNIX")"
INJECTOR_WIN="Z:${INJECTOR_REAL//\//\\}"

hook_args=(start "$API_PORT" "--my_port=$MSG_PORT")
attach_args=(attach "$API_PORT" "--my_port=$MSG_PORT")
if [[ -n "${WECOM_HOOK_KEY:-}" ]]; then
    hook_args+=("--key=$WECOM_HOOK_KEY")
    attach_args+=("--key=$WECOM_HOOK_KEY")
fi

# 后台守护：若 WXWork.exe 因手机端退出/重登触发自重启导致脱钩，自动调用 inject_tool.exe attach 重新注入
WATCHDOG_PID_FILE="/tmp/wecom-hook-watchdog.pid"
if [[ -f "$WATCHDOG_PID_FILE" ]]; then
    old_wd="$(cat "$WATCHDOG_PID_FILE" 2>/dev/null || true)"
    [[ -n "$old_wd" ]] && kill "$old_wd" 2>/dev/null || true
    rm -f "$WATCHDOG_PID_FILE"
fi
(
    sleep 15
    while true; do
        sleep 10
        if pgrep -fi 'WXWork\.exe' >/dev/null 2>&1; then
            if ! curl -fsS -m 2 "http://127.0.0.1:${API_PORT}/ping" >/dev/null 2>&1; then
                printf '[wecom-hook] WXWork.exe running but :%s/ping unreachable; re-attaching...\n' "$API_PORT"
                "${wine_env[@]}" "$wine_bin" "$INJECTOR_WIN" "${attach_args[@]}" >/dev/null 2>&1 || true
            fi
        fi
    done
) >/tmp/wecom-hook-watchdog.log 2>&1 &
echo $! > "$WATCHDOG_PID_FILE"

printf '[wecom-hook] Launching WXWork.exe via %s (api=%s, msg=%s)\n' "$INJECTOR_WIN" "$API_PORT" "$MSG_PORT"

if [[ "${WINE_X11_OWNED_FRAME:-0}" == 1 ]]; then
    exec "${wine_env[@]}" "$wine_bin" explorer.exe /desktop "$INJECTOR_WIN" "${hook_args[@]}"
fi
exec "${wine_env[@]}" "$wine_bin" "$INJECTOR_WIN" "${hook_args[@]}"
