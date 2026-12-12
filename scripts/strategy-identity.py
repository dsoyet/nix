"""Laptop-only mTLS installation and cold rotation. No private key on laptop disk."""

import base64
from datetime import UTC, datetime, timedelta
import io
import gzip
import ipaddress
import json
from pathlib import Path
import subprocess as sp
import sys
import tarfile
from uuid import uuid4
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID

PIN = "0bea967fa1f19a4ebb64ba7fd439de86fc51be5c"
HERE = Path(__file__).resolve().parent


def issue(name, issuer=None, days=90):
    key = ec.generate_private_key(ec.SECP256R1())
    subject = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, name)])
    signer = issuer[1] if issuer else key
    now = datetime.now(UTC)
    cert = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(issuer[0].subject if issuer else subject)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=2))
        .not_valid_after(now + timedelta(days=days))
        .add_extension(x509.BasicConstraints(ca=issuer is None, path_length=None), True)
        .add_extension(x509.SubjectAlternativeName([x509.DNSName(name)]), False)
        .add_extension(
            x509.SubjectKeyIdentifier.from_public_key(key.public_key()), False
        )
        .add_extension(
            x509.AuthorityKeyIdentifier.from_issuer_public_key(signer.public_key()),
            False,
        )
        .add_extension(
            x509.KeyUsage(
                True,
                False,
                False,
                False,
                False,
                issuer is None,
                issuer is None,
                False,
                False,
            ),
            True,
        )
        .sign(signer, hashes.SHA256())
    )
    return cert, key


def encoded(pair):
    cert, key = pair
    return {
        "leaf.crt": cert.public_bytes(serialization.Encoding.PEM),
        "identity.key": key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ),
    }


def deploy(mode, windows, linux, address, source, gateway, python):
    for ip in (address, source):
        assert ipaddress.IPv4Address(ip).is_private
    ca = issue("strategy-channel")
    server = issue("strategy-channel.internal", ca)
    client = issue("strategy-runner", ca)
    common = {"authority.crt": ca[0].public_bytes(serialization.Encoding.PEM)}
    cfg = dict(
        audience="sha-identity",
        host=address,
        port=4198,
        cert="leaf.crt",
        key="identity.key",
        ca="authority.crt",
    )
    svc = dict(
        cfg,
        instance="channel_probe",
        rpc=address,
        gateway=gateway,
        source=source,
        fingerprint=client[0].fingerprint(hashes.SHA256()).hex(),
    )
    files = (
        common
        | encoded(server)
        | {
            "server.json": json.dumps(svc).encode(),
            "trading_server/__init__.py": b"",
            "main.py": b"import sys,runpy,os;sys.path.insert(0,os.path.dirname(__file__));runpy.run_module('trading_server.strategy_identity',run_name='__main__')",
        }
    )
    for name in ("strategy_protocol.py", "strategy_identity.py"):
        files["trading_server/" + name] = sp.check_output(
            [
                "git",
                "-C",
                HERE.parents[1] / "trading-server",
                "show",
                PIN + ":src/trading_server/" + name,
            ]
        )
    issue_id = uuid4().hex
    ps = (HERE / "strategy-identity.ps1").read_text(encoding="utf8")
    ps = (
        "$s=[IO.MemoryStream]::new([Convert]::FromBase64String('"
        + base64.b64encode(gzip.compress(ps.encode())).decode()
        + "')); & ([scriptblock]::Create([IO.StreamReader]::new([IO.Compression.GzipStream]::new($s,[IO.Compression.CompressionMode]::Decompress)).ReadToEnd()))"
    )
    payload = dict(
        mode=mode,
        python=python,
        issue=issue_id,
        files={k: base64.b64encode(v).decode() for k, v in files.items()},
    )
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w") as tar:
        for name, data in (common | encoded(client)).items():
            member = tarfile.TarInfo(name)
            member.size = len(data)
            member.mode = 0o400
            tar.addfile(member, io.BytesIO(data))
    root = "/var/lib/strategy-identity"
    ssh = ["ssh", "-T", linux]
    sp.run(
        ssh
        + [
            f"sudo install -d -m 0700 {root}/{issue_id} && sudo tar -xf - -C {root}/{issue_id}"
        ],
        input=buf.getvalue(),
        check=True,
    )
    sp.run(
        [
            "ssh",
            "-T",
            windows,
            "powershell",
            "-NoProfile",
            "-EncodedCommand",
            base64.b64encode(ps.encode("utf-16-le")).decode(),
        ],
        input=json.dumps(payload).encode() + b"\n",
        check=True,
        timeout=100,
    )
    sp.run(ssh + [f"sudo ln -sfnT {issue_id} {root}/current"], check=True)
    print(
        "identity installed",
        issue_id,
        "expires",
        server[0].not_valid_after_utc.isoformat(),
    )


if __name__ == "__main__":
    if len(sys.argv) != 8 or sys.argv[1] not in ("install", "rotate"):
        sys.exit(
            "install|rotate windowsSSH linuxSSH privateIP sourceIP gateway runtimePython"
        )
    deploy(*sys.argv[1:])
