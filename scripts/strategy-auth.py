"""Extend active scoped Authelia configuration in place on Aliyun. Run as root."""
import json
import os
import pwd
import subprocess
import tempfile
from pathlib import Path

def command(*args):
    return subprocess.check_output(args,text=True).strip()

def main():
    assert command("hostname")=="aliyun"
    service="authelia-main"
    pid=command("systemctl","show","-P","MainPID",service)
    proc=Path("/proc",pid)
    binary,flag,files=(proc/"cmdline").read_bytes().decode().strip("\0").split("\0")
    assert flag=="--config"
    base,clients,jwks=files.split(",")
    target=Path("/etc/systemd/system.control/authelia-main.service.d/70-strategy.conf")
    assert not target.exists()
    settings=json.loads(Path(clients).read_text())
    existing=settings["identity_providers"]["oidc"]["clients"]
    extra=json.loads(Path("strategy-clients.json").read_text())
    assert not {x["client_id"] for x in extra}&{x["client_id"] for x in existing}
    existing.extend(extra)
    account=pwd.getpwnam(service)
    path=Path(tempfile.mkdtemp(dir="/var/lib/authelia-main",prefix="strategy-"))
    path.chmod(0o750)
    os.chown(path,0,account.pw_gid)
    new=path/"clients.json"
    new.write_text(json.dumps(settings))
    new.chmod(0o400)
    os.chown(new,account.pw_uid,account.pw_gid)
    config=",".join([base,str(new),jwks])
    env=dict(os.fsdecode(item).split("=",1) for item in (proc/"environ").read_bytes().split(b"\0") if b"=" in item)
    result=subprocess.run([binary,"validate-config",flag,config],env=env,capture_output=True)
    if result.returncode:
        raise RuntimeError("Authelia validation failed")
    print("validated")
    target.write_text(f"[Service]\nExecStart=\nExecStart={binary} --config {config}\n")
    def restart():
        subprocess.run(["systemctl","daemon-reload"],check=True)
        subprocess.run(["systemctl","restart",service],check=True)
        subprocess.run(["curl","-fsS","--retry","8","--retry-all-errors","--retry-delay","1","--max-time","6","https://dsoleaf.top/auth/.well-known/openid-configuration"],stdout=subprocess.DEVNULL,check=True)
    try:
        restart()
    except Exception:
        target.unlink()
        restart()
        raise

if __name__=="__main__":
    main()
