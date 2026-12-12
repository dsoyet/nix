# Strategy Server 只读发布 · 2026-12-13

上海与新加坡分别固定应用 revision 和源树 NAR hash。启用前需要笔记本预置同版本只读包和 Linux 依赖。应用来自 dsoyet/strategy-server，交易客户端只带 dsoyet/trade 的 bootstrap.py、client.py 与 strategy_protocol.py。详见该项目 PHASE4A.md。整机构建在笔记本的隔离 Linux builder 中执行，预置已核对的 Git 归档为 name=source 的递归 SHA256 store path。服务器无需访问 GitHub。

## Phase 6A 常驻身份核验

上海固定 4c38048，新加坡固定 8b6095f。后者在本机监听尚未就绪时最多等待 10 秒，不放宽身份检查。发布包还包含 trade 46f2dfb 的 strategy_identity 模块。Windows 监听端固定兼容版本 0bea967。strategy-peer.timer 每五分钟以独立 systemd 身份完成两次签名挑战，失败时查看 strategy-peer.service 退出码。仅可核对当前交易进程状态。生产 Manager 不挂审批路由，不设置 APPROVAL_ORIGIN，不分发交易凭据。两地保留现有入口和 DNS。严禁把同源子路径当成独立审批来源。

上海通过私网双向 TLS 1.3 连接 Windows StrategyIdentity 服务。现有 TradingServer 无需重启。专属虚拟服务账户只读 Python 运行环境、发布和身份文件，仅日志目录可写。服务绑定私网源地址限制与客户端指纹。Linux 密钥由 root 保管，仅通过 LoadCredential 交给 strategy-peer。OVH 使用 strategy-identity.service 常驻 Unix Socket，专属用户组，双向核对 UID 并验证客户端 PID。均无交易分派器。

轮换由笔记本使用 Python 3.13 和 cryptography 执行 scripts/strategy-identity.py rotate，依次传入 Windows 与上海 SSH 别名、交易端私网 IP、上海私网 IP、区域网关及现有运行时 Python 绝对路径。首次安装用 install。私钥仅在内存生成，使用 SSH 标准输入写入两端独立版本目录。单次签发 90 天，CA 私钥不持久化，到期前人工轮换整条链。切换时身份检查短暂不可用。先核查 Windows 服务 Running，再启动上海 strategy-peer.service 并检查结果。失败时核对两个版本目录及当前链接，拒绝过期、未知 CA 和指纹不匹配，不回退到明文或旧信任。紧急停用可停止 StrategyIdentity 或 strategy-identity.service，不影响交易服务。生产没有审批和策略执行授权。

## 自定义状态

自 340b03a 起。实例目录 history.sqlite 由运行器持有，模式 0600。Manager 根据 view.json 的 hasState 标记提供全新启动或显式恢复，无法直接读取状态正文。恢复请求绑定当前安装，受限控制服务在 /run/strategy-start 为本次 systemd 启动短暂传递安装标识。升级保留 StateDirectory 和 /etc/strategy 下的安装，不要将运行数据打入发布包。交易开关保持关闭。

## 行情与定时唤醒

自 17c4a2b 起，保留旧版本与各自状态。strategy-run@ 使用 KillMode=mixed，正常停止时主进程先唤醒 wait_quote 并允许隔离脚本退出。TimeoutStopSec 是整个服务退出清理的上限，不是行情等待时间。检查定时唤醒应区分脚本解除阻塞、行情租约释放及服务完全退出三个时点。

## 受限 Web 安装（Phase 5B）

Phase 5B 初始版本为 528decc。策略输入通过 AST 静态检查和只读区域目录核对。检查 strategy-catalog.timer、/run/strategy-discovery/catalog.json 的时间与权限，禁止把账户内容写入日志。Manager 通过 /run/strategy-control/stage 向 inbox 原子移动请求。systemd 的 DirectoryNotEmpty 忽略 .new，首次安装须使用 .create。变更监听路径后重启 strategy-control.path 并核对 Paths。旧只读 CLI 仍保留。

每个实例的可信 ScriptTrader 仅将受限 JSON 接口提供给隔离 Python 子进程。要求 Linux x86-64、Landlock ABI 3 及 seccomp，隔离失败禁止退回直接执行。生产不配置交易授权监听器和交易凭据。身份验收临时端点已撤除。

## 自定义策略（Phase 4B）

两区已用 7164405 将固定槽位迁移为 strategy-run@ 模板。日常增删策略使用 Strategy Server 仓库的 strategy.py，经 SSH 调用 /etc/strategy-admin。策略程序安装不涉及系统发布。保留 /etc/strategy 下的版本目录和活动链接，保留 /var/lib/private/strategy-runs 及其私有父目录的访问边界。Manager 只读挂载展示目录。重启后不自动重放策略。控制监听从固定文件迁移到 DirectoryNotEmpty 后应检查 strategy-control.path 的 Paths，必要时单独重启监听。

## 当前机器上的局部发布

现网系统基底与本仓库主分支有差异。禁止为了更新策略程序而把无关的交易、认证或主机变更一起激活。保留初始系统及每次应用发布的 GC root。按主机分别执行。

1. 核对已安装的基础 flake、系统 profile、活动 drop-in 以及依赖版本。首次叠加前，基础 flake 的 toplevel 必须与运行中系统完全相同。后续局部升级仍使用这份未导入策略模块的基底。不要对已包含模块的完整系统重复叠加。
2. 笔记本设置项目 Git 环境，运行 scripts/strategy-stage.ps1 -Target 目标 -Revision 完整提交 -Base 目标基础配置绝对路径。脚本只接受新的已推送版本，检查传输摘要，使用目标机已有 Nix 输入构建并 dry-activate。当前脚本复用已安装依赖 b8679893。升级依赖须使用新目录和新 pin。缺失的公共缓存由笔记本或受信 Nix cache 提供。
3. 审查 dry-activate 输出。常规升级只应重启 strategy-web 并保留 所有运行中的 strategy-run@ 实例。先记录原系统路径、运行进程 MainPID 和 InvocationID。确认后在该主机执行以下步骤，其中 rev 为已核对的完整提交。

```sh
set -e
old=$(readlink -e /run/current-system)
test "$old" = "$(readlink -e /nix/var/nix/profiles/system)"
new=$(readlink -e /nix/var/nix/gcroots/strategy-$rev)
sudo nix-env -p /nix/var/nix/profiles/system --set "$new"
sudo "$new/bin/switch-to-configuration" switch
systemctl is-active strategy-web strategy-control.path caddy
systemctl show 'strategy-run@*.service' -p InvocationID,MainPID
```

4. 验证公网跳转、认证、API、WebSocket 和行情心跳。回退时将 profile 设回 old 并执行旧路径下的 switch-to-configuration switch。回退至首次安装以前要先处理在运行的策略。不得直接删除正在使用的旧版本或 GC root。
5. 当主机基底与主分支完成核对后，可直接使用 hosts 下的版本和 modules/services/strategy.nix 做整机部署。部署前验证所有应用文件已预置。当前版本要求 host 外部保留 /var/lib/strategy-releases、/var/lib/strategy-deps、/etc/strategy 和独立 StateDirectory。

## 上海认证和反代

现网已存在单独的交易 MCP 和 Authelia 覆盖。scripts/strategy-auth.py 与 strategy-caddy.sh 用于首次从旧覆盖迁移，不在日常升级重复执行。前者在受保护目录合并现行客户端和 strategy-clients.json，校验配置后重启 Authelia。后者在 sha 站点中插入应用 route.caddy，验证后 reload。部署已完成。若要回退，先确认未叠加更新的覆盖，只移除新增的 70-strategy.conf 和 zzz-strategy.conf，执行 daemon-reload、重启 authelia-main 与 reload caddy。保留原有认证策略、路由和密钥。后续更新其他服务的覆盖必须合并这两项变更并检查 systemd 最终 ExecStart。

OIDC 客户端只使用 openid 和 profile，限定原有 owner 双因素策略。禁止授予交易 scope。日志跳过 /strategy/*，不保存回调参数。首次登录依赖认证站点。既有会话在当地验证 8 小时，急需收回时应在相应区域清理本地会话。
