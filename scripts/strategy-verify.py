"""Hash the complete set of files, ignoring archive timestamps and order."""
import hashlib
import json
import sys
import tarfile
from pathlib import Path


def fingerprint(path):
    files = {}
    if path.is_dir():
        for item in [path, *path.rglob("*")]:
            st = item.lstat()
            if st.st_uid != 0 or st.st_mode & 0o022 or item.is_symlink():
                raise PermissionError(item)
            if item.is_file():
                key = item.relative_to(path).as_posix()
                files[key] = hashlib.sha256(item.read_bytes()).hexdigest()
            elif not item.is_dir():
                raise ValueError(item)
    else:
        with tarfile.open(path) as archive:
            for member in archive:
                if member.isfile():
                    key = Path(member.name).as_posix()
                    files[key] = hashlib.sha256(archive.extractfile(member).read()).hexdigest()
                elif not member.isdir():
                    raise ValueError(member.name)
    if not files:
        raise ValueError(path)
    return hashlib.sha256(json.dumps(files,sort_keys=True).encode()).hexdigest()


for entry in sys.argv[1:]:
    print(fingerprint(Path(entry)))
