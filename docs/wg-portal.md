# WireGuard Portal 运维

[WireGuard Portal 2.3.1](https://github.com/h44z/wg-portal/releases/tag/v2.3.1) 运行在阿里云。Caddy 为 https://wg.dsoleaf.top 提供 HTTPS。Web 和度量分别只监听 127.0.0.1:8888 和 127.0.0.1:8787。Authelia 回调为 https://wg.dsoleaf.top/api/v0/auth/login/authelia/callback。仅允许 share 通过双因素授权，Portal 再要求 owners 组并以该组映射管理员。首次登录只为通过两层限制的用户创建记录。设备均由管理员创建，无公开注册、自动 peer 或初始 API Token。

## 第一次创建接口和设备

通过门户创建 Server Interface。名称必须与 Nix 模块一致（默认 wg0）。保留 Portal 预填的 10.203.47.1/24 与 51820。已核对可见 ECS VPC 172.21.0.0/20、本机 Wi-Fi 192.168.50.0/24 和旧 VPN 192.168.64.0/24。其他设备所在的局域网仍需管理员核对。

| 客户端默认配置 | 值 |
| --- | --- |
| 网络和 AllowedIPs | 10.203.47.0/24 |
| Endpoint | wg.dsoleaf.top:51820 |
| PersistentKeepalive | 25 秒 |
| DNS | 默认留空，继续使用现有解析器 |

保存后为每台设备单独创建 peer。下载配置或向受信设备展示二维码。服务端每个设备正常分配自己的 /32，客户端将 VPN 网段的流量交给 WireGuard。默认无公网 NAT 或出口转发。新增其他私网路由时，同时调整 Portal 路由和明确的 NixOS 防火墙规则。改变网段或端口时同时调整 Nix 模块、Portal 和客户端配置。

注销设备时先禁用并确认旧配置断开。重新启用后确认可达。删除后旧配置应永久失效。设备变更保存在 Portal 数据库，无需 Git 提交或 NixOS 部署。

## Authelia 不可用时

通过可信 HTTPS 访问门户本地登录。应急账号为 recovery@wgportal.local，管理员在安全环境中从阿里云专属 SOPS 文件取出初始密码并保存到密码管理器。不要依赖开机日志。首次创建数据库时由配置引导账号，后续应同时维护数据库账号和应急密码记录。部署后应演练 Authelia 不可用的场景。

## 持久化与备份

数据库 /var/lib/wg-portal/sqlite.db 保存接口和 peer。私钥字段以 SOPS 提供的固定 passphrase 加密。Portal 进程的 CAP_NET_ADMIN 可操作此宿主网络命名空间中的接口、路由和 WireGuard 内核状态，因此应视为网络控制平面的一部分。

每日使用 SQLite 在线备份接口生成一致副本，在 /run 中校验，再用 age 加密到 /var/lib/wg-portal-backups，保留 14 天。管理员和 aliyun 可解密。应把密文另存到独立介质，避免云盘故障同时丢失库和备份。恢复需匹配原 SOPS 数据库 passphrase，详见[恢复流程](recovery.md)。
