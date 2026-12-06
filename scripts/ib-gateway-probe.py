"""Bounded IB API acceptance against loopback; emit no account identifiers or balances."""

import argparse
import json
import os
import socket
import tempfile
import threading
import time
from pathlib import Path

from ibapi.client import EClient
from ibapi.contract import Contract
from ibapi.execution import ExecutionFilter
from ibapi.wrapper import EWrapper


class Probe(EWrapper, EClient):
    def __init__(self):
        EClient.__init__(self, self)
        self.accounts = []
        self.ack = threading.Event()
        self.initialized = threading.Event()
        self.done = set()
        self.errors = set()
        self.rows = dict(positions=0, orders=0, executions=0, contracts=0, history=0, market=0)
        self.summary_fields = set()
        self.market_type = None

    def connectAck(self):
        self.ack.set()

    def nextValidId(self, orderId):
        self.initialized.set()

    def managedAccounts(self, accountsList):
        self.accounts = [a for a in accountsList.split(",") if a]
        self.done.add("accounts")

    def error(self, reqId, errorTime, errorCode, errorString, advancedOrderRejectJson=""):
        self.errors.add((reqId, errorCode))

    def currentTime(self, timestamp):
        if timestamp > 0:
            self.done.add("time")

    def accountSummary(self, reqId, account, tag, value, currency):
        if value not in ("", "N/A"):
            self.summary_fields.add(tag)

    def accountSummaryEnd(self, reqId):
        self.done.add("summary")

    def position(self, account, contract, position, avgCost):
        self.rows["positions"] += 1

    def positionEnd(self):
        self.done.add("positions")

    def openOrder(self, orderId, contract, order, orderState):
        self.rows["orders"] += 1

    def openOrderEnd(self):
        self.done.add("orders")

    def execDetails(self, reqId, contract, execution):
        self.rows["executions"] += 1

    def execDetailsEnd(self, reqId):
        self.done.add("executions")

    def contractDetails(self, reqId, details):
        self.rows["contracts"] += 1

    def contractDetailsEnd(self, reqId):
        self.done.add("contracts")

    def marketDataType(self, reqId, marketDataType):
        self.market_type = marketDataType

    def tickPrice(self, reqId, tickType, price, attrib):
        if price > 0 and tickType in (1, 2, 4, 66, 67, 68):
            self.rows["market"] += 1
            self.done.add("market_data")

    def historicalData(self, reqId, bar):
        self.rows["history"] += 1

    def historicalDataEnd(self, reqId, start, end):
        self.done.add("history")

    def forbidden(self, *args, **kwargs):
        raise PermissionError("Trade operations are disabled in this probe")

    placeOrder = cancelOrder = reqGlobalCancel = exerciseOptions = reqAutoOpenOrders = forbidden


def wait_until(predicate, limit):
    deadline = time.monotonic() + limit
    while time.monotonic() < deadline:
        if predicate():
            return True
        time.sleep(0.2)
    return False


def inspect_api(port, client_id):
    api = Probe()
    reader = None
    try:
        api.connect("127.0.0.1", port, client_id)
        reader = threading.Thread(target=api.run, daemon=True)
        reader.start()
        if api.initialized.wait(10) and wait_until(lambda: "accounts" in api.done, 4):
            contract = Contract()
            contract.symbol, contract.currency = "EUR", "USD"
            contract.secType, contract.exchange = "CASH", "IDEALPRO"
            api.reqCurrentTime()
            api.reqAccountSummary(101, "All", "NetLiquidation,TotalCashValue,AvailableFunds")
            api.reqPositions()
            api.reqAllOpenOrders()
            api.reqExecutions(102, ExecutionFilter())
            api.reqContractDetails(103, contract)
            api.reqMarketDataType(1)
            api.reqMktData(104, contract, "", False, False, [])
            api.reqHistoricalData(105, contract, "", "1 D", "1 hour", "MIDPOINT", 0, 2, False, [])
            wait_until(lambda: {"time", "summary", "positions", "orders", "executions", "contracts",
                                "history", "market_data"} <= api.done, 16)
            api.cancelMktData(104)
        evidence = {
            "server_version": api.serverVersion(),
            "handshake": api.ack.is_set(),
            "initialized": api.initialized.is_set(),
            "accounts": len(api.accounts),
            "callbacks": sorted(api.done),
            "summary_fields_present": sorted(api.summary_fields),
            "rows": api.rows,
            "market_data_type": api.market_type,
            "request_error_codes": sorted(api.errors),
        }
        return evidence, api.accounts
    finally:
        api.disconnect()
        if reader:
            reader.join(2)


def inspect_rpc(port, client_id, account):
    from trading_server.bootstrap import prepare

    with tempfile.TemporaryDirectory(prefix="ib-rpc-", dir=os.environ.get("XDG_RUNTIME_DIR")) as directory:
        base = Path(directory)
        old_cwd = Path.cwd()
        prepare(base / "runtime")
        from trading_server.service import Runtime
        from vnpy.rpc import RpcClient

        settings = base / "ib.json"
        settings.write_text(json.dumps({"TWS地址": "127.0.0.1", "TWS端口": port,
                                        "客户号": client_id, "交易账户": account}), encoding="utf-8")
        settings.chmod(0o600)
        with socket.socket() as rep, socket.socket() as pub:
            rep.bind(("127.0.0.1", 0))
            pub.bind(("127.0.0.1", 0))
            urls = [f"tcp://127.0.0.1:{sock.getsockname()[1]}" for sock in (rep, pub)]
        cfg = {
            "runtime": str(base / "runtime"), "allow_connections": True, "allow_trading": False,
            "_config_path": str(base / "config.json"), "rpc": dict(zip(("rep", "pub"), urls)),
            "gateways": [{"name": "IB_LIVE", "kind": "ib", "enabled": True, "auto_connect": True,
                          "enable_trading": False, "setting_file": str(settings)}],
        }
        runtime = Runtime(cfg)
        client = RpcClient()
        try:
            client._socket_req.connect(urls[0])
            wait_until(lambda: runtime.status.snapshot()["IB_LIVE"]["state"] == "READY", 25)
            snapshot = client.get_gateway_snapshot("IB_LIVE", timeout=5000)
            return {"state": snapshot["status"]["state"],
                    "rows": {kind: len(snapshot[kind]) for kind in ("accounts", "positions", "orders", "trades")}}
        finally:
            client._context.destroy(linger=0)
            runtime.close()
            os.chdir(old_cwd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=4001)
    parser.add_argument("--client-id", type=int, default=41)
    parser.add_argument("--vnpy", action="store_true")
    args = parser.parse_args()
    if not 1 <= args.client_id <= 2**31 - 2 or not 1 <= args.port <= 65535:
        parser.error("Use a nonzero, unused client ID and a valid loopback port.")
    if os.name != "nt":
        os.umask(0o077)
    evidence, accounts = inspect_api(args.port, args.client_id)
    if args.vnpy:
        evidence["vnpy_rpc"] = (
            inspect_rpc(args.port, args.client_id + 1, accounts[0])
            if len(accounts) == 1 and evidence["initialized"]
            else {"state": "ACCOUNT_SELECTION_OR_LOGIN_REQUIRED"}
        )
    print(json.dumps(evidence, sort_keys=True))
    return 0 if evidence["initialized"] and accounts else 1


if __name__ == "__main__":
    raise SystemExit(main())
