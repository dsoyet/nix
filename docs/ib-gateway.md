# OVH IB Gateway

`hosts/ovh/default.nix` 启用 `services.ibGateway`。NixOS 的 `virtualisation.oci-containers` 生成 `podman-ib-gateway.service`，由独立账号运行 rootless Podman。容器内运行 Gateway、IBC、Xvfb、x11vnc 和 TCP 代理。Trading Server 与 MCP 各自管理生命周期。

生产使用 [GNZSNZ 10.50.1j](https://github.com/gnzsnz/ib-gateway-docker/releases/tag/v10.50.1j-stable)，固定至 `sha256:46e1254923b14e98e7fae1146b3bb0451e4439d75dabf85cf633f23a29ee324c`。部署前使用 Cosign 验证了镜像签名，签名身份为上游对应 tag 的发布工作流。

| 接口 | OVH 地址 | 容器端口 |
| --- | --- | --- |
| TWS API Live | `127.0.0.1:4001` | 4003 |
| VNC | `127.0.0.1:5900` | 5900 |

模块默认 Live、只读和 VNC 关闭。OVH 显式启用 VNC。由 `tradingMode` 选择一个模式，其对应的监听端口由 `livePort` 或 `paperPort` 配置。预留的 Paper 模式映射到容器 4004，本次验收使用 Live。API 和 VNC 监听地址仅支持 IPv4 回环。

## 首次登录

在本机建立仅绑定回环的 SSH 隧道，保持终端运行。

```sh
ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:15900:127.0.0.1:5900 share@51.79.173.2
```

另开一个自己的终端读取 VNC 密码。请在 VNC 客户端输入密码，避免把密码复制到聊天或日志。

```sh
ssh -t share@51.79.173.2 'sudo cat /run/secrets/ib-gateway-vnc-password'
```

1. TigerVNC Viewer 使用 `127.0.0.1::15900`，有独立端口字段的客户端填主机 `127.0.0.1`、端口 `15900`。
2. 选择 **IB API** 和 **Live**，手动输入 IBKR 凭据，再在手机上批准本次登录。
3. 若出现已有会话冲突，保留原会话并退出本次登录。IBC 设置为 `secondary`，二次认证超时则退出，手动模式等待你下次输入。
4. 登录后进入 **Configure → Settings → API → Settings**，确认 **Read-Only API** 已勾选。之后再运行只读探针。[IBKR API 配置](https://www.interactivebrokers.com/support/faq/content/configure-tws-ib-gateway-api-28236629)

## 凭据和状态

- `secrets/ovh-ib-gateway.yaml` 仅由管理员和 OVH 解密。sops-nix 在 `/run/secrets` 提供由 `ib-gateway` 所有、模式 `0400` 的 VNC 密码。x11vnc 通过只读文件挂载和 `-passwdfile` 读取密码。
- OVH 的登录用户名、密码和 Mobile Authenticator TOTP URI 使用仅 OVH 可解密的 `secrets/ovh-ib-login.json`。sops-nix 只向 `ib-gateway` 提供三个模式为 `0400` 的运行时文件。IBC 生成的登录配置位于容器的 tmpfs。
- TOTP 扩展由固定的 IBC 3.24.2 发行包和对应源文件构建。只对识别出的 Mobile Authenticator 窗口提交一次验证码，不将种子或验证码写入日志。登录失败可从 VNC 手动处理。若更换凭据或镜像，重新构建并在受控窗口重新创建容器，以刷新挂载。
- `/var/lib/ib-gateway/settings` 是需要备份的 Gateway 状态。由 `ib-gateway` 所有，权限 `0700`，映射到容器 `/home/ibgateway/tws_settings`。加密备份并与 SOPS 的 age 密钥分开管理。
- rootless 镜像和层位于服务账号的 `.local/share/containers/storage`，可从固定 digest 恢复。systemd/journald 管理进程和日志。

## 运维与健康检查

```sh
systemctl status podman-ib-gateway
sudo journalctl -u podman-ib-gateway -b
sudo systemctl restart podman-ib-gateway
sudo ss -ltn '( sport = :4001 or sport = :5900 )'
```

| 状态 | 判定依据 |
| --- | --- |
| 停止或启动中 | systemd 的 inactive 或 activating |
| 等待登录或手机审批 | VNC 登录窗口或二次认证提示，结合 IBC 日志 |
| 基础设施正常 | systemd active、容器运行、Java 与 Xvfb 存活 |
| API 就绪 | TWS 握手及初始化回调成功，服务器时间请求有响应 |
| 业务可用 | Live 账户查询成功，行情资格单独核对 |
| 断线或故障 | 根据 TWS 探针、IBC 日志、systemd 状态和重启计数判断 |

TCP 代理可以在登录前监听。诊断时先确认 GUI 会话，再确认 API 握手。启用 TOTP 时，systemd 在容器自行退出后也会启动它。重试间隔为 60 秒，15 分钟内最多启动 3 次。核对错误后可用 `systemctl reset-failed podman-ib-gateway` 清除启动限制。Gateway 内部的 Auto Restart 仍用于日常续用会话，下一次完整登录才需要 TOTP。

在有 Trading Server 锁定依赖的 Linux 环境运行探针。它使用独立客户端 ID，打印统计和状态。追加 `--vnpy` 可验证隔离的 VeighNa Runtime 和 RPC 路径。若客户端 ID 已占用，先换一个经过确认可用的 ID。行情权限不足与 API 握手结果分别判断。

```sh
uv run python /etc/nixos/scripts/ib-gateway-probe.py --port 4001 --client-id 41 --vnpy
```

升级时审核上游启动脚本和端口，验证新 digest 的签名，备份 settings，并在隔离容器确认兼容性。再更新 `image` 与 `digest`，构建和部署 `#ovh`。遇到镜像回归时恢复上一对 pin；回到本次部署前可运行 `sudo nixos-rebuild switch --rollback`，或显式选择第 9 代。回滚系统配置会保留 `/var/lib/ib-gateway`，版本间的设置格式兼容性需单独核实。每日重启、周期重新认证和实际断网重连待实盘登录后验证。

## 首次部署实测

2026-12-09，OVH 第 23 代完成一次从登录窗口开始的自动登录。IBC 提交 Mobile Authenticator 验证码后完成认证。独立只读 API 探针完成握手，确认 1 个账户并收到服务器时间和行情回调。已检查本次启动的 journal，未发现用户名、密码、TOTP URI 或种子。下一次 IBKR 周期性强制认证仍待观测。回滚到第 21 代可恢复手动登录；第 22 代曾因当前 Podman 不接受 tmpfs 的 uid/gid 参数而启动失败。

OVH 第 10 代于 2026-12-06 部署。smolvm 隔离预检验证了镜像拉取、Java、Xvfb 和 TCP 代理。在 OVH 上额外验证了容器重建后设置目录保留、SSH 转发后的 RFB 3.8 握手、VNC 要求密码、IBKR 远端 TCP 4000/4001 可达，以及原有 Caddy、Trading Server 和 Trading MCP 的进程连续运行。

登录窗口显示时，容器约占 216–219 MB 内存，两次 CPU 采样约为 11–16%。服务目录约 2.1 GiB，含镜像层及 rootless 容器存储。设置目录约 20 KiB，宿主系统盘剩余约 23 GiB。实盘握手、界面只读状态、行情及 VeighNa RPC 等待账号登录后验证。
