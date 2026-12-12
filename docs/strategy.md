# Strategy Server 发布 · 2026-12-13

上海与新加坡分别固定应用 revision 和源树 NAR hash。启用前需要笔记本预置同版本只读包和 Linux 依赖。应用来自 dsoyet/strategy-server，交易客户端只带 dsoyet/trade 的 bootstrap.py、client.py 与 strategy_protocol.py。详见该项目 PHASE4A.md。整机构建在笔记本的隔离 Linux builder 中执行，预置已核对的 Git 归档为 name=source 的递归 SHA256 store path。服务器无需访问 GitHub。

## 当前生产通道

两地应用 b1dab36，Trading Server b64e314。用户在现有 /strategy/ 详情页用原 Authelia 会话确认本次授权。信任 Manager、本人部署的服务器和私网。后端复核范围及运行绑定。普通 RPC 与 MCP 不变。生产 strategy_rpc.execution_enabled=true，gateways 按区域列出现有网关。本人授权后可真实报撤。核对 /strategy/api/capabilities 的 gateways 对象，区分执行开关和当前账户就绪状态。

- OVH 使用 /run/strategy-v1/trading.sock 和 strategy-channel 组。按用户和进程区分 Manager 和运行器。离线构建前将 trade 固定提交用 git archive 完整解包到名为 source 的目录，核对模块 hash 后用 nix-store --add-fixed --recursive sha256 导入。局部构建会替换基底的 trading-server.nix，先核对 dry-activate。依赖锁未变，原 Python 环境复用。
- 上海只允许 Aliyun 私网主机连接 Windows 私网 TCP 4199，传输无 TLS。保留原 WinSW 运行环境，app 下按提交部署 src，配置目录保留 server.json，使用 server-提交号.json。新增 strategy_rpc，enabled 和 web_review 为 true，audience 为 sha，gateways 为本区域 QMT 与 CTP 的名称列表，host 和 source 分别限制本机及上海私网地址。Windows 防火墙同步限制源、目标和端口。旧 StrategyIdentity 服务已禁用，两个区域不再运行证书探针。
- 分区切换前记录账户、持仓、活动委托和运行实例，在线备份 SQLite。先验证上一地区再继续。回滚 OVH 用原系统代际 42，上海用 31。Windows 停止 TradingServer 后恢复原 WinSW XML 备份再启动。禁止覆盖当前交易流水。重连后对照网关状态与快照，核对 MCP 逐笔确认、合约目录及租约。QMT 重启后可先用 resolve_contract 解析已知合约。休市快照不能作为实时行情。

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
