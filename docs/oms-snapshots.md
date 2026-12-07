# Trading Server 快照及回滚

OVH 和 CS89 在各自机器的私有运行目录保存账户和持仓快照。上海与 OVH 的 MCP 只通过原有 RPC 与 OAuth 查询。快照不跨主机同步。

- CS89 使用 `%ProgramData%\TradingServer\data\oms-snapshot.sqlite3` 和既有 data ACL。
- OVH 使用 `/var/lib/trading-server/runtime/oms-snapshot.sqlite3`，由现有 systemd 服务账号读写。文件权限为 `0600`。

Trading Server 的 `get_server_status` 报告持久化健康状态，账户与持仓工具分别报告 `live`、`cached` 或 `unavailable`。MCP 的 HTTP 健康检查反映 RPC 是否可达，柜台关闭时仍可查询已保存的快照。诊断时只记录条数、状态和时间。

Windows 用 `service.ps1 -Action rollback -PreserveFirewall` 恢复上一程序版本。上海切回启用国内 MCP 的上一代。OVH 回退到不含本次快照改动的版本时使用第 12 代。恢复 Flake 的对应版本，避免下一次部署重新应用已回退的更改。两个平台均应保留 SQLite 文件。旧程序启动时会忽略快照文件。
