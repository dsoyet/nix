# 上海 Trading MCP 与 CS89

CS89 只启用 `CTP_LIVE`。Windows 服务的安装、更新和回滚见 Trading Server 仓库中的 `docs/CS89-DEPLOYMENT.md`。SOPS 文件 `secrets/cs89-ctp.json` 的接收者为管理员和 CS89。柜台认证在 CS89 上完成，上海 NixOS 无需柜台凭据。

| 用途 | 地址 |
| --- | --- |
| CS89 Trading Server RPC 请求 | `tcp://172.21.11.246:4101` |
| CS89 Trading Server RPC 事件 | `tcp://172.21.11.246:4102` |
| 上海 MCP 本机健康检查 | `http://127.0.0.1:18865/healthz` |
| 上海 MCP 公共地址 | `https://sha.dsoleaf.top/mcp/trading` |
| OAuth Issuer | `https://dsoleaf.top/auth` |
| OAuth Client ID | `trading-cn-chatgpt` |
| OAuth Scope | `trading-cn:read`、`offline_access` |

Phase 2 的查询和订阅管理通过 4101 请求端口完成。4102 保留供原生 RPC 客户端接收事件。CS89 的阿里云安全组仅允许 `172.21.11.245/32` 访问两个端口。由于部署时 Windows 防火墙配置文件处于禁用状态，主访问边界由安全组提供。主机已配置同范围的防火墙规则，配置文件保持原状态。

上海 MCP 使用独立 OAuth Client、Audience 和 Scope，继续复用现有 Authelia。ChatGPT 添加连接时使用上表地址和公共 Client ID，客户端密钥留空，完成双因素认证后调用 `get_gateway_status`、`get_accounts`、`get_positions` 或 `get_tick`。CTP 行情、交易前置和数据同步应分别核对。两套 MCP 各自发现本节点网关。

上海节点通过 `#aliyun` 部署。Caddy 转发新路径，原有天勤路径继续使用原地址。回滚时从已部署的代次切回上一版本，并恢复对应的 Flake 源配置。CS89 可独立停止或回滚 Windows 服务。
