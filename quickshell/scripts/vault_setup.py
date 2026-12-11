#!/usr/bin/env python3
"""Create the island vault, or adopt an existing KeePass database.

  vault_setup.py                  create a new vault (asks for a master password)
  vault_setup.py --use X.kdbx     copy an existing .kdbx into place
"""
import argparse
import getpass
import os
import shutil
import subprocess
import sys

DIR = os.path.expanduser("~/.local/share/island-vault")
DB = os.path.join(DIR, "vault.kdbx")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--use", help="existing .kdbx to copy in")
    args = ap.parse_args()

    if not shutil.which("keepassxc-cli"):
        print("keepassxc-cli not found (pacman -S keepassxc)")
        return 1
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    if os.path.exists(DB):
        print(f"{DB} already exists; refusing to overwrite it.")
        return 1

    if args.use:
        shutil.copy2(os.path.expanduser(args.use), DB)
    else:
        pw = getpass.getpass("New master password: ")
        if not pw or pw != getpass.getpass("Repeat: "):
            print("Passwords empty or different.")
            return 1
        proc = subprocess.run(["keepassxc-cli", "db-create", "-p", DB],
                              input=f"{pw}\n{pw}\n".encode(), capture_output=True)
        if proc.returncode != 0:
            print(proc.stderr.decode())
            return 1
    os.chmod(DB, 0o600)
    print(f"Vault ready at {DB}")
    print("Add entries with:  keepassxc-cli add -u USER -p ~/.local/share/island-vault/vault.kdbx 'Group/Title'")
    return 0


if __name__ == "__main__":
    sys.exit(main())
