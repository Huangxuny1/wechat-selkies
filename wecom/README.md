# WeCom Selkies（独立镜像 · 5.0.13.8035 · 内置 Wine 11.20 · AMD64）

本项目是 `wechat-selkies` 的独立企业微信衍生镜像，基于 **LinuxServer Selkies (`ubuntunoble`, Ubuntu 24.04)** 与 **[pujx233/wecom-linux](https://github.com/pujx233/wecom-linux)（企业微信 `5.0.13.8035-8~rc12` + 内置私有补丁版 Wine 11.20）**，通过 WebRTC 在浏览器中运行企业微信，并预留了运行时外挂 Hook（如 [WindySha/wxwork-hook](https://github.com/WindySha/wxwork-hook)）的注入开关。

> **架构限制**：仅支持真实 `linux/amd64`（`x86_64`）主机。

## 架构说明

- **基础镜像**：`ghcr.io/linuxserver/baseimage-selkies:ubuntunoble`（Ubuntu 24.04 + Openbox + X11 + Selkies WebRTC + `stalonetray` 托盘）
- **企业微信运行层**：`com.qq.wecom.spark_5.0.13.8035-8.rc12_amd64.deb`（直接从 GitHub Releases 下载并校验 SHA256），内置针对 `5.0.13.8035` 适配的私有 **Wine 11.20**（WoW64 纯 amd64，无需 `i386` 依赖，无需第三方 `deepin-wine` 软件源），包含 CEF 107 / WeMail `5.0.13.1112` / 输入法 / 剪贴板 / 托盘 / 会议补丁
- **运行时 Hook 外挂**：支持通过环境变量在启动 `WXWork.exe` 时自动切换为 `inject_tool.exe` 注入模式，无需重编镜像；开启后自动关闭 `WECOM_SHARED_PE_IMAGE` 以配合 MinHook

## 快速开始

### 方式一：直接拉取 GHCR 预构建镜像

```bash
docker run -d \
  --name wecom-selkies \
  --shm-size=2gb \
  -p 3001:3001 \
  -v ./wecom-config:/config \
  -e PUID=1000 \
  -e PGID=100 \
  -e CUSTOM_USER=abc \
  -e PASSWORD=your-strong-password \
  ghcr.io/huangxuny1/wechat-selkies:wecom-edge
```

### 方式二：Docker Compose 源码构建

```bash
cd wecom
cp .env.example .env
# 编辑 .env 设置 PASSWORD（若与 wechat-selkies 同机运行，同时修改 HTTP_PORT / HTTPS_PORT）
docker compose up -d --build
```

启动后在浏览器访问：**`https://<服务器IP>:3001`**（注意是 `https://`，首次访问自签证书点击继续即可）。

## 运行时挂载 `wxwork-hook`

如需在运行期挂载 [WindySha/wxwork-hook](https://github.com/WindySha/wxwork-hook)（与本镜像内置的 `5.0.13.8035` 版本对齐）：

1. 编译得到 32 位 `inject_tool.exe`、`wxwork_hook.dll`，并准备好 `offsets.json`；
2. 将上述文件放入宿主机 `./wecom-config/hook/`（对应容器 `/config/hook/`）；
3. 启动容器时启用环境变量：

```bash
docker run -d \
  --name wecom-selkies \
  --shm-size=2gb \
  -p 3001:3001 \
  -p 127.0.0.1:18989:18989 \
  -v ./wecom-config:/config \
  -e PUID=1000 \
  -e PGID=100 \
  -e CUSTOM_USER=abc \
  -e PASSWORD=your-strong-password \
  -e ENABLE_WECOM_HOOK=true \
  -e WECOM_HOOK_DIR=/config/hook \
  -e WECOM_HOOK_API_PORT=8989 \
  -e WECOM_HOOK_MSG_PORT=9000 \
  -e WECOM_HOOK_EXPOSE_PORT=18989 \
  ghcr.io/huangxuny1/wechat-selkies:wecom-edge
```

验证注入是否成功：

```bash
# 容器内
docker exec wecom-selkies curl -fsS http://127.0.0.1:8989/ping
# 若配置了 WECOM_HOOK_EXPOSE_PORT=18989，可在宿主机本机访问
curl -fsS http://127.0.0.1:18989/ping
```

> **安全提醒**：`wxwork_hook.dll` 的 HTTP API 无内置认证，请勿将 `WECOM_HOOK_EXPOSE_PORT` 直接暴露到公网（建议仅绑定宿主机 `127.0.0.1` 或走内网/反代鉴权）。

## 环境变量说明

| 变量名 | 默认值 | 说明 |
| --- | --- | --- |
| `HTTP_PORT` / `HTTPS_PORT` | `3000` / `3001` | 宿主机映射端口（建议使用 HTTPS `3001`） |
| `PUID` / `PGID` | `1000` / `100` | 容器桌面会话的用户/组 ID |
| `CUSTOM_USER` / `PASSWORD` | `abc` / 必填 | Web UI Basic Auth 用户名与密码 |
| `TITLE` | `WeCom-Selkies` | Web UI 页面标题 |
| `TZ` / `LC_ALL` | `Asia/Shanghai` / `zh_CN.UTF-8` | 时区与语言环境 |
| `AUTO_START_WECOM` | `true` | 桌面就绪后是否自动启动企业微信 |
| `WECOM_DPI` | 空 | 可选 Wine DPI（如 `96`、`120`、`144`、`auto`） |
| `WINE_NATIVE_FILE_DIALOGS` | `0` | 轻量 Openbox 容器默认使用 Wine 文件框，避免依赖 XDG Portal |
| `WINE_NATIVE_FILE_MANAGER` | `0` | 关闭 XDG 宿主机文件管理器调用 |
| `ENABLE_WECOM_HOOK` | `false` | 是否启用运行时 Hook 注入启动 |
| `WECOM_HOOK_DIR` | `/config/hook` | 存放 `inject_tool.exe`、`wxwork_hook.dll`、`offsets.json` 的目录 |
| `WECOM_HOOK_API_PORT` | `8989` | `wxwork_hook.dll` 在容器 `127.0.0.1` 监听的 API 端口 |
| `WECOM_HOOK_MSG_PORT` | `9000` | 消息回调目标端口（默认 `127.0.0.1:<port>/msg`） |
| `WECOM_HOOK_KEY` | 空 | 可选传入 `inject_tool.exe --key=...` |
| `WECOM_HOOK_EXPOSE_PORT` | 空 | 可选通过 `socat` 将 `0.0.0.0:<port>` 转发到 `127.0.0.1:<WECOM_HOOK_API_PORT>` |
| `SHM_SIZE` | `2gb` | 共享内存大小，建议至少 `2gb` |
| `ENABLE_WECOM_NIGHTLY_RESTART` | `false` | 是否启用凌晨定时停启 |

## 持久化目录与日志

所有数据持久化在宿主机挂载的 `/config`：

- **Wine 前缀与账号/聊天数据**：`/config/.local/share/wecom/prefix`
- **启动日志**：`/config/.local/share/wecom/logs/launch.log`、`/tmp/wecom-start.log`
- **浏览器侧栏文件上传下载目录**：`/config/Desktop`
- **外挂 Hook 目录**：`/config/hook`

## 已知限制

1. **仅支持真实 `linux/amd64`（`x86_64`）主机**：在 Apple Silicon（ARM64）上通过 Rosetta 2 模拟 `linux/amd64` 时不支持 Wine WoW64 的 32 位 GDT 切换，需部署在真实 `x86_64` Linux 服务器/NAS 上。
2. **无原生 Pelorus / AT-SPI 控件树**：企业微信运行在 Wine 内，Linux AT-SPI2 无法直接读取其内部控件树。
3. **企业安全合规**：请遵守所在企业的终端安全策略与腾讯企业微信用户协议；使用 DLL 注入/Hook 存在触发企业微信风控或违规风险，请仅在授权与测试环境使用。
