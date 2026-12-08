# Portfolio order preview rollout

OVH exposes order permissions and preview through the existing Trading MCP URL.
Authelia grants trading:preview only to the existing OVH Trading MCP client and
its existing two-factor authorization policy. The current NixOS policy admits
BTCUSDT USDⓈ-M perpetual preview for PORTFOLIO_USD, up to 0.01 base units and
1,000 USDT notional. The preview performs no trading action.

The mutation scopes, operator public key and allowed account actions are
separate from the preview grant. Production keeps submissions stopped. The
local service socket uses Linux peer credentials and adds no public listener.
A root-created /run/trading-order-stop file blocks submissions while preserving
cancellation for separately authorized callers. /run/trading-order-revoked
blocks both mutation actions while preserving queries and preview. Use the
declarative policy for a change that must survive a reboot.

The order journal is in the Trading Server runtime directory. Retain the
journal and existing Gateway reconciliation state when rolling back. The
legacy native trade RPC will return to the previous generation's policy if
Trading Server is rolled back. Roll back the Shanghai OAuth grant and OVH
MCP together when removing the preview rollout.

[Trading Server order protocol](https://github.com/dsoyet/trade/blob/f517bf7c5ac886db21c08d4f17b0e40baac2ac33/docs/ORDER-RPC.md)
