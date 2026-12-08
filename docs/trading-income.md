# OVH Binance income sources

Both Binance gateways share the existing Trading Server OMS database. The
Portfolio USDⓈ-M ledger keeps its existing identity and cursor. The Spot
ledger adds independent source partitions for wallet, transfers, BFUSD and
Simple Earn. The existing OAuth resource and account:read grant cover both
income tools. Only the Trading Server and Trading MCP pins change.

For post-deploy checks, compare BFUSD history and summary over a fixed
offset-qualified interval. Verify that the direct product reward and the
wallet credit resolve to one daily payout, and that campaign credits remain
separate. Check per-source coverage and verify one combined result with
separate currency groups. Compare the same fixed query across a service
restart.

The wallet posting time is the reported receipt time for mirrored daily
rewards. Avoid adding BFUSD and USDT. For paper trails, use the exchange
ledger query and its coverage cutoff rather than account equity changes.
Rollback restores the earlier service versions and retains the database.

[Trading Server source documentation](https://github.com/dsoyet/trade/blob/9868164e206f12f6489b0b73bad56dc0e0e80983/docs/INCOME-HISTORY.md)
