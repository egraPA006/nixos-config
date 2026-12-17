"""Read a portable Bitwarden export and provision this host's declared items."""

import getpass
import json
import subprocess
import sys
import warnings
from pathlib import Path

from bwJsonDecryptor import DecryptionError, decrypt, get_keys


def main(export, names_file, installer):
    encrypted = json.loads(Path(export).read_bytes())
    with open("/dev/tty", "w") as terminal, warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        password = getpass.getpass("Bitwarden export password: ", stream=terminal)
    keys = get_keys(encrypted, password.encode("utf-8"))
    vault = json.loads(decrypt(encrypted["data"], *keys))
    names = set(json.loads(Path(names_file).read_text()))
    items = [
        {key: item[key] for key in ("name", "type", "notes", "sshKey") if key in item}
        for item in vault["items"]
        if item.get("name") in names and not item.get("deletedDate")
    ]
    return subprocess.run(
        [installer, "install-export"], input=json.dumps(items), text=True, check=False
    ).returncode


if __name__ == "__main__":
    try:
        sys.exit(main(*sys.argv[1:]))
    except (
        OSError,
        ValueError,
        TypeError,
        KeyError,
        EOFError,
        getpass.GetPassWarning,
        DecryptionError,
    ):
        sys.exit(
            "Cannot read the password-protected Bitwarden export. Check the file and export password."
        )
