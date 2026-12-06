# 阿里云 WeChat Service

`#aliyun` 从锁定的 [WeChat Service Flake](https://github.com/dsoyet/wechat) 导入 systemd 模块。服务名和运行用户均为 `wechat-service`。服务开机启动，失败后由 systemd 重启，日志进入 journald。

## 网络与权限

内部 API 地址为 `http://127.0.0.1:8765`。本次未添加 Caddy 站点或防火墙规则。跨服务器调用可通过 WireGuard 到达阿里云，再用授权 SSH 隧道访问回环服务。建立隧道后，受信任调用方使用自己的 Bearer API Key。

```sh
ssh -N -L 127.0.0.1:8765:127.0.0.1:8765 <ssh-user>@192.168.64.1
```

`trading-server` 和 `ops` 各有独立 API Key，可提交和查询本客户端的通知，不能读取另一客户端的通知。本次未在 Trading Server 配置客户端。DeepSeek 使用 `deepseek-flash`。相关密钥存于 `secrets/aliyun-wechat.yaml`，由 sops-nix 解密成 root 专用文件，再由 systemd 凭据接口注入。

## 状态与管理

`/var/lib/wechat-service/credentials.json` 持久化登录，`messages.sqlite3` 记录 Context Token、长轮询游标、入站消息、队列、会话和用量。仅专用账号可访问状态目录。SQLite 备份应通过 SQLite 备份接口完成。启动迁移后的实例前要停止旧实例，以免同一个 Bot 并行收消息。

```sh
systemctl status wechat-service
journalctl -u wechat-service -b
curl --fail http://127.0.0.1:8765/healthz
curl --fail http://127.0.0.1:8765/readyz
sudo -u wechat-service env WECHAT_SERVICE_DATA_DIR=/var/lib/wechat-service wechat-service audit status
```

如果迁移凭据失效，先停止服务，再在 SSH 终端重新登录，最后启动服务。登录和状态命令不显示现有凭据。

```sh
sudo systemctl stop wechat-service
sudo -u wechat-service env WECHAT_SERVICE_DATA_DIR=/var/lib/wechat-service wechat-service login
sudo systemctl start wechat-service
```

主动推送记录区分 iLink 接受、结果未知和手机人工确认。任何新入站消息都会让以前的空闲基线失效。只有观察到真正的手机通知后才使用 `audit observe` 记录送达。

## 验收记录

2026-12-06 在阿里云第 10 代完成迁移和验证。使用原绑定继续轮询，没有重新扫码。本机旧实例已停止，其 SQLite 计划保留为回滚资料；服务器副本取消了 7 个旧检查点。

- 手机确认收到 DeepSeek 自动回复及通知 API 验证消息。重启后核对登录状态、已保存的 2 轮对话、284 tokens 用量及 7 个新计划均保留。
- `/healthz` 和 `/readyz` 均为 200。匿名请求返回 401，冒用调用方返回 403，跨客户端读取返回 404，重复幂等键与不同内容返回 409。
- 在部署相关的 systemd unit、Nix Store TOML、SOPS 加密文件和本次服务日志中检查了已用凭据，未发现明文。Caddy、Authelia、天勤 MCP 及 WireGuard Portal 的进程保持原 PID。两台主机的系统构建和 `nix flake check` 均通过，构建使用与锁文件 NAR 哈希一致的本地输入，解决 GitHub 归档下载超时。

七个检查点以北京时间 2026-12-06 21:44:25 收到的最后一条手机消息为起点。以下均为已持久化的计划，手机送达结果待记录。

| 空闲时长 | 北京时间 |
| --- | --- |
| 1 小时 | 12-06 22:44:25 |
| 6 小时 | 12-07 03:44:25 |
| 12 小时 | 12-07 09:44:25 |
| 24 小时 | 12-07 21:44:25 |
| 48 小时 | 12-08 21:44:25 |
| 72 小时 | 12-09 21:44:25 |
| 7 天 | 12-13 21:44:25 |

## 回滚

此次部署以前的阿里云系统为第 8 代。需要回滚时先停止服务，选择第 8 代并执行激活，保留服务器状态数据供核查。同步撤回 `/etc/nixos` 中此次引入的声明式配置，以免后续构建再次引入服务。恢复在本机运行之前，应确认阿里云实例已停止，并先处置两边未执行的旧测试计划。

```sh
sudo systemctl stop wechat-service
sudo nix-env -p /nix/var/nix/profiles/system --switch-generation 8
sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch
```
