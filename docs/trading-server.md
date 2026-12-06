# OVH 交易服务

`#ovh` 启用 `trading-server.service`。模块固定 [trade 仓库](https://github.com/dsoyet/trade) 的 Git 提交和源码哈希，Nix 在构建期间获取源码。`uv` 在首次启动时安装 `uv.lock` 中的 Binance 和 IB Linux 依赖，随后的启动复用这一版本的环境。更新时在模块中同时修改 Git 提交和源码哈希。

服务状态与虚拟环境位于 `/var/lib/trading-server`，依赖下载缓存位于 `/var/cache/trading-server`，日志由 journald 管理。GitHub 用于构建，首次准备 Python 环境还需访问 PyPI、`files.pythonhosted.org` 及 `simulation.vnpy.com`。

RPC 只监听 `127.0.0.1:4101` 和 `127.0.0.1:4102`。通过 SSH 隧道访问时，同时转发两个端口。RPC 调用者可以提交交易指令，只向受信任的账户开放隧道。

客户端启动前设置 `LANGUAGE=en_US`（PowerShell 使用 `$env:LANGUAGE = "en_US"`），与 OVH 的 vn.py 枚举翻译一致。服务端和客户端的语言不同会导致包含合约对象的 RPC 快照无法反序列化。

服务自动连接 Binance 现货和统一账户，并启用两者的交易功能。实际报撤单仍受币安 API Key 权限约束。sops-nix 解密 `secrets/ovh-trading.json`，systemd 通过 `LoadCredential` 将 JSON 文件交给服务。

`IB_LIVE` 自动连接 OVH 本机的 IB Gateway Live API `127.0.0.1:4001`。连接参数和账户标识通过 `secrets/ovh-ib-trading.json` 加密，systemd 以凭据文件交给 Trading Server。IB Gateway 仍由账号持有人通过 VNC 登录，IB 的 Trading Server 交易开关保持关闭。认证后 Trading Server 按 `ib_market_contracts` 查询合约信息，初始值为 `EUR-USD-CASH.IDEALPRO`。现有 MCP 的只读 OAuth 客户端可以查询 IB 账户和持仓，并按需订阅已发现的合约。

检查状态时可通过正式 MCP 调用 `get_gateway_status` 和 `get_tick`。IB 返回的无报价值会在进入 OMS 前过滤。休市时实时订阅可能等待首笔报价，历史 K 线可单独查询。若 Gateway 登录后 Trading Server 仍显示 `WAITING_MANUAL`，先检查 TWS API 是否就绪，再从受信任的本机 RPC 调用 `connect_gateway("IB_LIVE")`。查询空持仓时需同时确认 `positions_initialized=true`。

受管理的行情订阅每个 Gateway 最多 16 个合约，全局 128 个租约，未主动释放的租约 30 秒到期。Portfolio 成交对账使用运行目录中的持久化游标。切换版本前后查询两套 Binance Gateway 的 `READY`、私有 WebSocket、账户、持仓和活动委托，并检查成交同步状态。切换版本及回滚都保留 `/var/lib/trading-server/runtime`。

```sh
sudo systemctl status trading-server.service
sudo journalctl -u trading-server.service -b
sudo cat /var/lib/trading-server/runtime/status.json
```

回滚系统配置可使用 `sudo nixos-rebuild switch --rollback`。各版本的 Python 环境保存在独立目录，回滚会复用对应版本的环境及同一个运行状态目录。
