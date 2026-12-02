# Cloudflare OS 設置腳本

[English README](README.md)

一個簡單的腳本，用於快速設置和運行 Cloudflare OS 本地開發環境。

## 為什麼有這個腳本

官方的 `cloudflare-os` 快速啟動假設你已經有可用的 `.dev.vars` 和所有依賴安裝完成。這個腳本自動化設置過程，並為 LAN 訪問提供 workaround（上游目前仍只綁定 localhost）。

上游狀態：

- Issue [#86](https://github.com/cloudflare/cloudflare-os/issues/86)（自訂 port 被忽略 / `localhost:8787` 寫死）已由 [PR #126](https://github.com/cloudflare/cloudflare-os/pull/126) 修復（2026-08-10 合併）。`pnpm run-local --port 8899` 與 `VITE_BACKEND_HOST=localhost:8899` 現在可用，前端 WebSocket 與 gatekeeper `BASE_URL` 都會跟著走。
- LAN 綁定（`--address` / `--ip 0.0.0.0`）上游仍**不支援**。`scripts/run-dev-server.ts` 只會推導 `--port` 給 wrangler，本身仍綁 localhost。所以這裡的 `--lan` 仍是 best-effort workaround（限制見下）。

## 功能

- 自動安裝 pnpm（如果未安裝）
- 檢查 Node.js 版本（需要 v22.18.0+）
- 克隆或更新 cloudflare-os 倉庫
- 安裝所有依賴
- 創建默認 `.dev.vars` 文件
- 支持自訂 `--port`（轉交給上游 `pnpm run-local --port`）
- 支持本地網絡（LAN）訪問（best-effort workaround）

## 使用方式

### 基本使用（localhost 模式）

```bash
curl -fsSL https://raw.githubusercontent.com/anomixer/cloudflare-os-setup/main/cloudflare-os-setup.sh | bash
```

或者下載腳本後執行：

```bash
chmod +x cloudflare-os-setup.sh
./cloudflare-os-setup.sh
```

### LAN 模式（允許其他設備訪問）

```bash
./cloudflare-os-setup.sh --lan
./cloudflare-os-setup.sh --lan --port 8899
```

這會設置 `VITE_BACKEND_HOST=<LAN_IP>:<PORT>` 讓 gatekeeper `BASE_URL` 使用 LAN 可達的 origin，並執行 `pnpm run-local`（不帶 `--port`，避免上游 `dev-server-config.ts` 的優先級邏輯將 `backendHost` 強制覆蓋回 `localhost:<PORT>`）。上游會自動從 `VITE_BACKEND_HOST` 擷取該 port 給 wrangler。

> **限制：** 上游 `scripts/run-dev-server.ts` 不會把 `--ip`/`--address` 轉給 wrangler，所以 wrangler 本身仍只聽 localhost。其他設備要連線，必須另加 TCP forwarder，例如：
>
> ```bash
> # forward 0.0.0.0:8787 -> 127.0.0.1:8787
> socat TCP-LISTEN:8787,bind=0.0.0.0,fork TCP:127.0.0.1:8787
> ```
>
> 本腳本刻意**不**用 raw `wrangler dev` 繞過 `pnpm run-local`，因為那會跳過前端 build 與 gatekeeper `wrangler.dev.jsonc` 生成，一定會壞。

### 自訂 port

```bash
./cloudflare-os-setup.sh --port 8899
```

會轉為 `pnpm run-local --port 8899`。上游會驗證必須是整數 `1-65535`。等價手動寫法：`VITE_BACKEND_HOST=localhost:8899 pnpm run-local`。

**注意：** 上游從來沒有 `--lan` flag。LAN 訪問是本地 workaround，不是上游功能。

## 系統要求

- Node.js 22.18.0 或更高版本（上游直接以 Node 原生執行 `scripts/*.ts` 所需）
- Linux/macOS（需要 bash）
- 網絡連接（用於克隆倉庫和安裝依賴）

## 腳本流程

1. 檢查並安裝 pnpm
2. 驗證 Node.js 版本
3. 克隆/更新 cloudflare-os 倉庫
4. 安裝 npm 依賴
5. 創建 `.dev.vars` 配置文件
6. 啟動開發服務器

## 注意事項

- 首次運行會克隆整個 cloudflare-os 倉庫，可能需要一些時間
- 上游本地開發入口已重構：`pnpm run-local` 現在是 `node scripts/run-local.ts`（舊為 `scripts/run-local.mjs`），server 是 `scripts/run-dev-server.ts`（舊為 `run-dev-server.js`）。不要直接呼叫 `wrangler dev`——會跳過前端 build 與 gatekeeper `wrangler.dev.jsonc` 生成。
- 使用 `--lan`/`--port` 選項時，請確保防火牆允許所選 port 的入站連接（預設 8787）
- 生產環境建議使用 Cloudflare Tunnel 或其他安全方式暴露服務
- 官方默認只綁定 `127.0.0.1` 是出於安全考慮

## 替代方案

### 使用 Cloudflare Tunnel（官方推薦）

對於生產環境或遠程訪問，建議使用 Cloudflare Zero Trust 的 Private Network 功能：

```bash
# 安裝 cloudflared
docker run -d \
  --name cloudflared \
  --network host \
  -v ~/.cloudflared:/etc/cloudflared \
  cloudflare/cloudflared:latest \
  tunnel run
```

### 使用反向代理

```nginx
server {
    listen 80;
    server_name your-lan-ip;
    
    location / {
        proxy_pass http://127.0.0.1:8787;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

## 原始項目

- [cloudflare/cloudflare-os](https://github.com/cloudflare/cloudflare-os)
- [Issue #86: 自訂 port 被忽略 / localhost:8787 寫死（已由 PR #126 修復）](https://github.com/cloudflare/cloudflare-os/issues/86)

## License

MIT
