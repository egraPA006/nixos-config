"""Dispatch Pino commands declared by NixOS modules."""

import json
import os
import sys
from pathlib import Path


def help_for(path, node):
    print(("Usage: " + path + " " + node["usage"]).rstrip())
    print(node["description"])
    if node["commands"]:
        print("\nCommands:")
        for name, child in node["commands"].items():
            print(f"  {name:<16} {child['description']}")
    if node["helpText"]:
        print("\n" + node["helpText"].rstrip())


def main(manifest, args):
    node = json.loads(Path(manifest).read_text())
    path = ["pino"]
    handler = None
    handler_depth = 0
    while True:
        if node["handler"]:
            handler = node["handler"]
            handler_depth = len(path)
        if not args or args[0] not in node["commands"]:
            break
        name, *args = args
        path.append(name)
        node = node["commands"][name]

    command = " ".join(path)
    if args and args[0] in ("help", "--help", "-h"):
        if len(args) > 1:
            sys.exit(f"{command}: help must be the final argument")
        help_for(command, node)
    elif not args and (
        not handler or (node["commands"] and not node["runWithoutArgs"])
    ):
        help_for(command, node)
    elif handler and (not args or node["usage"]):
        os.execv(handler, [handler, *path[handler_depth:], *args])
    else:
        sys.exit(
            f"{command}: unknown argument {args[0]!r}. Run '{command} help' for usage."
        )


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
