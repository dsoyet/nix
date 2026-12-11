# Trading Server order authorization

The regional Trading MCP connectors use their existing owner-only OAuth
clients. Each client grants preview, submission and cancellation to the
owner for all supported accounts reachable through that connector.

Trading Server has one global live policy per instance. Connected accounts
with native trading capabilities inherit it automatically. The Gateway and
account are verified by Trading Server and are part of the confirmation
digest. Confirm the exact preview before submitting or cancelling.

On OVH, root can create /run/trading-order-stop to stop both submission
and cancellation while leaving reads and previews available. To keep
mutations disabled across reboots, set allow_trading to false in the
declarative configuration. On CS89 the signed RPC policy provides the path
for the equivalent stop file.

Keep the operation database and native reconciliation state when rolling
back. Restore matching Trading Server, MCP and their configuration together.

[Trading Server order protocol](https://github.com/dsoyet/trade/blob/main/docs/ORDER-RPC.md)
