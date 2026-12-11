# OVH IB_LIVE 同步与交易授权审查

审查日期为 2026-12-12，以下时间均为北京时间。

## 原始需求和提交历史

| 项目 | 首次可定位的提交 | 需求依据 |
| --- | --- | --- |
| OVH 独立 Ed25519 操作审批 | 12-08 17:01:54，Trading Server `f517bf7`；MCP 同时在 `efb76b4` 暴露操作入口 | Phase 3 §4 要求验证 OAuth access token 的签名、调用身份、账户和操作权限，拒绝未认证 RPC。附件未指定另设 Ed25519 操作签名、公钥文件或审批服务。12-08 对话另确认预览会返回独立审批要求，说明验收时已看到实现行为。 |
| OVH 静态合约名单 | 12-08 17:07:10，Nix `58f2bc5`，唯一条目为 BTCUSDT USDⓈ-M 永续 | Phase 3 §8 指定首批 Gateway 和合约类别，§4 要求最小权限和网关、账户限制。附件未要求静态逐合约名单，也未指定该唯一条目。该名单是 Portfolio 预览上线配置。 |
| OVH 单笔数量和名义金额上限 | 同一 Nix 提交，分别设置 `0.01` 和 `1000`，每分钟 2 次 | Phase 3 §7 明确要求支持可配置的数量、名义价值和频率限制。具体默认数值及向 IB 继承的规则未在原始附件中指定。 |
| 上海 QMT OAuth 显式确认 | 12-10 11:25:48，MCP `bf6d419`；11:26:48 由 Nix `589fbcd` 接入生产凭据 | Git 显示这是上海 MCP 与 CS89 跨机交易的上线方案。历史资料可验证确认方式及验收，但未找到一份可独立核对的原始 QMT 需求附件。 |
| 上海 QMT 动态合约与原生规则 | 12-10，MCP `0b5c605`、Trading Server `74b114c`、Nix `71405fb` | QMT 上线记录说明初期限额和静态名单随后移除，改为按证券代码解析、使用原生报价和柜台规则，并核对实时资金和可卖数量。此决定针对 QMT。 |

原始 Phase 3 §3.3 要求以 `client_order_id` 做持久化幂等，遇到超时先查单，不能重发。§7 要求先记意图并可紧急停新单。§9.2 要求正式验收默认不产生真实订单。原始附件为本次 Codex 聊天附带的《Phase 3：Trading Server 交易指令与 MCP 权限控制》。

## 现有架构

OVH 采用本机 Unix Socket，通过 `SO_PEERCRED` 核验 Trading MCP 服务 UID。MCP 校验现有 Authelia token，并按 preview、submit、cancel scope 分流。Trading Server 还核验账户、操作、策略、紧急停单和绑定具体请求的 Ed25519 签名，持久化意图后才可能请求交易所。生产配置只有 Portfolio preview 的 OAuth 授权和 venue 操作，没有配置独立签名公钥，且全局新单开关关闭。

上海 MCP 与 CS89 Trading Server 部署在不同主机。上海模式校验 OAuth subject 和三个独立操作 scope，保存预览 ID、摘要、意图、到期时间。确认调用必须提交相同的摘要及 `confirm=true`。通过现有内部 RPC 发送的确认消息带服务间 HMAC，后端再次核验主体、账户、动作和意图，并按持久化请求 ID 执行至多一次。该模式在生产不使用独立 Ed25519 私钥。HMAC 是服务认证凭据，独立操作人签名是另一种信任边界。

从提交顺序看，两个路径形成于不同时间，分别解决 OVH 的本机 Portfolio 预览和上海到 CS89 的跨主机 QMT 确认。未找到要求两地采用不同审批模型的用户决定，也未找到给 IB 继承 Portfolio 静态交易参数的用户决定。

上海生产记录支持正式 OAuth 授权与读查询、真实 CS89 RPC 的交易预览、拒绝缺权限和缺确认、以及模拟幂等验收。当时执行审计为零，未完成真实报撤单或公网交易工具正向执行测试。

## 统一方案及待确认决策

建议复用上海的预览与确认状态机、意图摘要和到期、主体绑定及持久化请求 ID。保留每个 Gateway 的账户授权和交易所适配，并让 Trading Server 再校验准确参数、实时状态、撤单归属、操作权限与紧急停单。相同的请求 ID 再次提交时读取既有结果，结果未知时只查状态。

OVH 可继续用现有 Unix Socket 和 `SO_PEERCRED` 认证本机服务，上海到 CS89 继续用既有服务 HMAC 认证跨机传输。这样可以统一用户的确认流程而不新增审批服务或跨机分发密钥。OVH 的信任假设会从独立操作人签名转为信任本机 MCP 按确认流程签发请求，切换须单独确认。若要求保留独立签名，可先统一预览与确认协议，让 OVH 现有签名选项继续可配置。

不应把上海服务密钥拷贝到 OVH，也不应将某一地区或 Gateway 的 scope 直接赋给另一个现有 OAuth 客户端。可单独评估是否为 OVH 增加写入 scopes 并重新授权，保留当前 issuer、audience 和客户端边界。IB 的价格、数量和合约验证应以当前合约元数据和券商行为为准，静态名单和单笔阈值是否启用另行决定。

## IB 同步与 GTC 预览

生产 Trading Server 实测 `AUTHENTICATED_INITIALIZING`，账户、合约、委托、成交的同步标记缺失，账户与持仓为缓存。最后一次观察到的 `1102` 恢复分支重置了全套状态，仅触发持仓和既有账户订阅。代码不会重新请求合约、委托及成交，账户订阅也缺少取消后重订步骤。修复候选在恢复时重建这些请求，并用匹配的完成回调更新同步证据。

在生产环境用独立非零客户端仅调用查询。IBKR 返回 1 个账户、1 条来自其他客户端的活动委托、0 条执行，账户、活动委托和成交查询都收到了完成回调。没有证据将该条委托的来源进一步确认为 IBKR Mobile。修复候选使用不绑定订单的 `reqAllOpenOrders`，通过其他客户端的 `permId` 区分外部委托。限价预览接受 DAY 和 GTC。本轮候选不开放 IB 实盘交易操作，不修改现网 OAuth 与审批配置。

候选使用已配置的券商账户，通过 `IB_PRIMARY` 调用预览。首个预加载的美股合约用于测试预览，未配置 IB 静态合约名单、单笔数量或名义金额上限。验证使用 Trading Server `de603fa` 与 Trading MCP `1928740` 的本地提交归档。Trading Server 95 项和 Trading MCP 38 项通过，Ruff、临时 Flake 的 `nix flake check` 及 OVH 系统构建通过。OVH 保持第 23 代。正式服务上的同步恢复、GTC 预览和公网 OAuth 工具调用仍待上线后验证。

## 来源

- [最初的 OVH 交易 RPC](https://github.com/dsoyet/trade/commit/f517bf7c5ac886db21c08d4f17b0e40baac2ac33) · [OVH 初始预览配置](https://github.com/dsoyet/nix/commit/58f2bc588163a5f73673002baa8b3c66e1948980)
- [上海确认协议](https://github.com/dsoyet/mcp/commit/bf6d4196f23ec075f9fabbf623ddab40f099083d) · [上海生产配置](https://github.com/dsoyet/nix/commit/589fbcd660443a68d1cca0dc03877f0bae70c63a) · [QMT 生产验收](https://github.com/dsoyet/trade/blob/474e98a8d4cdf300de3be528c95af5f1cab4a64a/docs/QMT-OMS-OAUTH.md)
- [IBKR 活动委托查询](https://interactivebrokers.github.io/tws-api/open_orders) · [IBKR 撤单归属说明](https://interactivebrokers.github.io/tws-api/cancel_order.html)
