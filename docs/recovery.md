# 恢复与回滚

## 系统回滚

通过 SSH 或云控制台选用上一代 NixOS。经授权后可运行 `sudo nixos-rebuild switch --rollback`。系统回滚不能恢复外部数据或回滚数据库写入。检查 SSH 和网络恢复后，再分别检查阿里云的 Web、认证、MCP、VPN、同步和 OSS。

## 主机重建

1. 在云控制台确认实例、启动模式、目标系统盘及可用备份。OVH 当前为 BIOS，配置中的 disko 设备路径必须在安装器中重新核对。分区、清盘和重装须单独授权。
2. 恢复该节点自己的 age 身份及已备份的 SSH 主机身份。通过获授权控制端从 Share Vault 恢复对应机器的原 age 身份，并核对派生公钥和本机权限。需要换钥时，按独立授权更新 recipients、轮换文件数据密钥并验证新主机解密。
3. 恢复持久化数据。阿里云 Authelia 的 SQLite 要与原存储加密密钥配套使用，OIDC 签名和 HMAC 密钥也应保留。恢复 Syncthing 的设备身份以保留现有配对。还原 Caddy 的 ACME 状态和网站目录。
4. 用对应 Flake 入口安装或部署。阿里云使用[重装流程](aliyun-install.md)。OVH 可在明确授权的重装中使用 `nixos-anywhere --flake .#ovh`。
5. 从云控制台和正常 SSH 路径验收启动，再验证各节点服务。阿里云的 `/storage` 按手动流程挂载。

备份和演练应验证解密权限、系统代与数据版本对应关系，以及云控制台恢复路径。只从隔离环境验证恢复流程，生产数据恢复须有明确授权。

## 恢复 Portal 与原有客户端

1. 找到要恢复的 `.sqlite3.age` 密文及同一代的 SOPS 数据库 passphrase，先在隔离环境中解密到 root 专用临时路径并运行 `sqlite3 -readonly <副本> 'PRAGMA integrity_check;'`。
2. 获得生产恢复授权后停止 Portal，备份当前 DB 及其 sidecar。将已校验快照以 `wg-portal:wg-portal`、`0600` 安装到 `/var/lib/wg-portal/sqlite.db`。旧库的 WAL、SHM 或 journal 必须与旧库一同归档并从目标路径分离，避免旧事务混入恢复副本。
3. 启动 Portal，核对原接口公钥与客户端记录、监听端口和防火墙。用两个之前已注册的客户端测试握手、互通及撤销。已有设备能继续使用原配置的前提是 DB 中接口身份、地址、监听端口和公网 Endpoint 保持一致。

这次首次引入 Portal，重装时跳过上述 Portal 数据恢复，从空库注册新设备。
