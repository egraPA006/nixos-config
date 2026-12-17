"""Apply the base-only part of a Boxflat preset to the re-1 MOZA R5."""

import json
import os
from pathlib import Path
import subprocess
import sys
import time


def find_r5():
    ports = []
    for tty in Path("/sys/class/tty").glob("ttyACM*"):
        usb = tty / "device" / ".."
        try:
            identity = tuple(
                (usb / key).read_text().strip()
                for key in ("idVendor", "idProduct", "product")
            )
        except FileNotFoundError:
            continue
        if identity == ("346e", "0004", "MOZA R5 Base"):
            ports.append(Path("/dev") / tty.name)
    if len(ports) != 1:
        sys.exit(f"Expected one MOZA R5 Base, found {len(ports)}.")
    port = ports[0]
    if not os.access(port, os.R_OK | os.W_OK):
        sys.exit(
            f"Cannot access {port}. Check the Boxflat udev rules and reconnect the R5."
        )
    return port


def read_setting(manager, key):
    # Boxflat waits only 50 ms per request, including serial startup.
    for _ in range(5):
        value = manager.get_setting(f"base-{key}", exclusive=True)
        if value is not None:
            return value
        time.sleep(0.05)
    raise RuntimeError(f"No R5 response for {key}.")


def describe(name, base):
    print(
        f"{name}: {base['limit'] * 2}° | speed {base['speed'] / 10:g}% | "
        f"damper {base['damper'] / 10:g}% | friction {base['friction'] / 10:g}% | "
        f"inertia {base['inertia'] / 10:g}% | spring {base['spring'] / 10:g}% | "
        f"high-speed damping {base['speed-damping']}% at {base['speed-damping-point']} km/h"
    )


def main(manifest, serial_data, fuser, action):
    profiles = {
        name: data["base"]
        for name, data in json.loads(Path(manifest).read_text()).items()
    }
    if action == "list":
        for name, base in profiles.items():
            describe(name, base)
        return
    if action != "status" and action not in profiles:
        sys.exit("Unknown R5 profile. Use pino wheel list.")

    from boxflat.connection_manager import MozaConnectionManager, MozaSerialDevice

    port = find_r5()
    if subprocess.run([fuser, "-s", port]).returncode != 1:
        sys.exit(
            f"{port} is busy. Quit Boxflat and other wheel configuration tools first."
        )
    manager = MozaConnectionManager(serial_data)
    # Boxflat discovery normally routes to any MOZA base or hub. Bind only the R5.
    manager._handle_devices({"base": MozaSerialDevice("base", str(port))})
    changed = []
    try:
        keys = next(iter(profiles.values()))
        current = {key: read_setting(manager, key) for key in keys}
        if action == "status":
            name = next(
                (name for name, base in profiles.items() if base == current), "custom"
            )
            describe(name, current)
            print(
                f"Max angle {current['max-angle'] * 2}° | hands-off protection {current['protection']} | rim inertia {current['natural-inertia']}"
            )
            print(
                f"Torque {read_setting(manager, 'torque')}% | game FFB {read_setting(manager, 'ffb-strength') / 10:g}%"
            )
            return

        target = profiles[action]
        # Set the rim and protection before changing rotation or effects.
        first = ("natural-inertia", "protection", "limit", "max-angle")
        for key in (*first, *(k for k in target if k not in first)):
            if current[key] == target[key]:
                continue
            changed.append(key)
            manager.set_setting(target[key], f"base-{key}", exclusive=True)
            time.sleep(0.05)
            if read_setting(manager, key) != target[key]:
                raise RuntimeError(f"R5 did not confirm {key}.")
        # Some firmware links the two rotation settings.
        for key in ("limit", "max-angle"):
            if read_setting(manager, key) != target[key]:
                raise RuntimeError(f"R5 did not retain {key}.")
        describe(action, target)
        print(f"Match the in-game steering lock to {target['limit'] * 2}°.")
    except RuntimeError as error:
        if changed:
            print(
                "Profile may be partially applied. Check pino wheel status.",
                file=sys.stderr,
            )
        sys.exit(str(error))
    finally:
        manager._handle_devices({})
        manager.shutdown()


if __name__ == "__main__":
    main(*sys.argv[1:])
