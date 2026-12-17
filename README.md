# Pino NixOS

## Architecture

Each host has a single declarative NixOS configuration. Change its aspects in
Git and rebuild. Pino handles runtime actions such as changing the display
layout, connecting a VPN or restoring saved installers.

| Change | Edit |
| --- | --- |
| Host user, aspects and imports | `hosts/<host>/default.nix` |
| Machine settings | `hosts/<host>/configuration.nix` |
| Displays and lighting | `hosts/re-1/monitors.nix` and `hosts/re-1/openrgb.nix` |
| Shared desktop SSH connections and key declarations | `modules/aspects/desktop/ssh.nix` |
| Hardware and filesystems | `hardware.nix` and `storage.nix` in the host directory |
| Windows plugins and game content | `hosts/re-1/music-plugins.nix` and `hosts/re-1/assetto-corsa.nix` |
| Desktop or server base | `modules/aspects/desktop/` or `modules/aspects/server/` |
| Shared policy | `modules/core/` |
| Den defaults and aspect dependencies | `modules/aspects/default.nix` |
| CLI registry and dispatcher | `modules/pino/default.nix` and `modules/pino/pino.py` |
| Rebuild, generations, diagnostics and app setup | `modules/pino/os/` |
| File backups, restore and encrypted vault export | `modules/pino/data/` |
| Online and offline credential provisioning | `modules/pino/provision/` |
| Remote installation and administration | `modules/pino/host/` (desktop only) |
| System installation and disk preparation | `install/` |
| Package definitions and small VPS installer | `pkgs/` |

`flake.nix` uses `import-tree` to discover `hosts/<host>/default.nix`.
Each host explicitly imports its own NixOS modules. Make new host files
visible to Git so the flake can discover them. `modules/aspects/default.nix`
sets Home Manager as the default Den user class.

`flake-parts` connects the per-system outputs in `pkgs/default.nix` to Den.
The desktop and CLI consume the same Clash Mi and server tools as the flake
through `pinoPackages`. The treefmt module provides `nix fmt` and its check.

Start with `modules/aspects/default.nix` to see which Nix module each aspect
loads. A directory import loads its `default.nix`. Variants such as
`music-full` point to a named file like `music/full.nix`. Shell and Python
helpers live in the owning aspect's `scripts/` directory.

Den sets the hostname and creates the NixOS and Home Manager accounts from
`den.hosts`. Every host includes `core` and `pino`. The sole declared user
is the Pino administrator and gets wheel. Before adding a second user,
set `pino.user.name` explicitly to the intended administrator in the host's
`configuration.nix`. Pino reads the home directory from the NixOS account.

Choose `desktop` or `server` in the host's includes. The desktop base sets up
networking, boot, SSH, desktop apps, audio and Bluetooth. Select hardware
aspects such as `nvidia` or `intel-laptop` alongside it. Both music variants
include the same audio base.
`assetto-corsa` includes `gaming-full`, which includes `gaming-lite`.
GNOME, development and LaTeX deliver their user settings through Den's
`provides.to-users.homeManager`.

Modules register runtime actions under `pino.subcommands`. Each command
contributes its description and handler; Pino generates help and Fish
completions from that declaration. See `modules/aspects/torrent/default.nix`.

## Hosts

| Host | Role |
| --- | --- |
| re-1 | Desktop with ext4 root, /data/fast and /data/slow, REAPER, games and LaTeX |
| la1n | Laptop with LUKS2 root, NAM and Guitar Pro |
| mosk | VPS configuration with VPN, web, Galene, Xray and telemt |
| halos | Small VPS configuration with VPN, web, Xray and telemt |

The server entries describe deployment targets. Their presence does not imply
a live VPS. When reusing a configuration, review disk layout, DNS, SSH identity
and VPN peers. Give each new machine a distinct hostname and keys.

Choose components in `hosts/<host>/default.nix` and set their options in
`hosts/<host>/configuration.nix`. For example, including `guitar-pro` makes
`pino.guitarPro.winePrefix` available. Removing the include also removes
its options, so Nix catches leftover settings when evaluating the host.
The GNOME aspect delivers system settings and Home Manager settings together.

## Installation

### Installer console

Boot a NixOS installer, obtain Git if it is not already available, and clone:

```bash
# Only if git is missing; this works without legacy Nix channels:
nix --extra-experimental-features 'nix-command flakes' shell github:NixOS/nixpkgs/20b1ddd1aa5ace70c9468305030aa4f9ef79671b#git
git clone https://github.com/egraPA006/nixos-config.git
cd nixos-config
lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
```

Select actual device paths, then run **one** installer command:

```bash
# Fresh desktop: formats ALL THREE selected disks after confirmation.
sudo install/install.sh re-1 --disk /dev/system --disk /dev/fast --disk /dev/slow

# Reinstall desktop: format only system; preserve existing labelled ext4 data disks.
sudo install/install.sh re-1 --disk /dev/system --disk /dev/fast --disk /dev/slow --keep-data

# Laptop: EFI + LUKS2-encrypted ext4 root.
sudo install/install.sh la1n --disk /dev/nvme0n1

# Already in the server installer console (BIOS, /dev/vda).
sudo install/install.sh mosk --disk /dev/vda --ssh-key-file /path/to/admin.pub
```

`/dev/system`, `/dev/fast` and `/dev/slow` are placeholders, not device names to
copy blindly. `--keep-data` requires the existing `pino-fast` and `pino-slow`
partition and filesystem labels; it refuses incompatible layouts before erasing
anything. It still erases the selected system disk. For manual/custom mounts,
prepare `/mnt` yourself and omit all `--disk` options. `repair` never partitions.
The existing `partition.sh` and remote `server-stage.sh` entry points still work.

The installer generates hardware configuration, installs NixOS including Pino,
copies the checkout, installs an optional public SSH key and asks for the desktop
user password. Servers require a public key. No Bitwarden login or application
setup happens in the live installer. Reboot and log in as the configured user.
Follow [Backup and recovery](#backup-and-recovery) for files and applications,
then [Secrets and SSH](#secrets-and-ssh) for credentials.

To reinstall the declared system and bootloader without repartitioning or
regenerating hardware configuration:

```bash
sudo install/install.sh repair <host>
```

## Everyday commands

- `pino os`: rebuild/update, generations, populate and diagnostics.
  `rebuild-test` activates temporarily; `provision` installs local Bitwarden credentials.
- On re-1, `pino monitor single|dual|tv` selects HP only, both displays or TV only
  with Super+Ctrl+1/2/3 respectively. HP stays at 100% and the TV at 200%.
  These shortcuts replace opening new windows for the first three favorites.
- In dual mode, put the pointer on the destination display and press Super+P.
  Choose a window with Left/Right or Tab, then press Enter or click to bring it
  there. Escape cancels. This replaces GNOME's display picker and leaves the
  display layout intact. The local Pull Window extension targets GNOME Shell 51.
- `pino music`: launch REAPER on re-1, run NAM with a saved model on la1n, or adjust latency.
- `pino torrent add <magnet>` (re-1): start Transmission on demand and use its configured download directory.
- `pino data`: backup and restore using an unlocked disk.
- `pino host`: list configured hosts; `pino host <host> ...` executes Pino over SSH.
- `pino desktop` / `pino server`: application and service commands.
- `pino vpn`: client connections, WiFi sharing and client creation.

Use `help`, `--help` or `-h` at a command node. Unknown commands and extra arguments
on no-argument commands are rejected. Legacy command paths are not supported.

Transmission starts on demand. Removing an aspect keeps its application data.
Use `pino os populate` after adding software that requires saved installers.
A normal rebuild works without the external disk.

### Music

Select JACK with two inputs and outputs in REAPER. Choose mono Input 2 on
the guitar track and enable record monitoring. The user service listens for
PipeWire graph changes and connects the Scarlett Solo guitar input and stereo
outputs. With the interface unplugged, REAPER follows the default stereo sink.

```bash
pino music reaper
pino music latency 64
pino music latency auto
# On the laptop, load a model from its configured amps directory:
pino music nam Clean
```

Port patterns are configurable in `pino.musicFull.connections`.

On re-1, opening REAPER from the desktop or with `pino music reaper`
starts the TwelveTake Lua bridge. Codex launches its matching MCP server
on demand. After applying the configuration, reopen REAPER and start a fresh
Codex session. Ask for the track count in the open project to check the connection.

The music aspects default to 128 samples at 48 kHz, configurable with
`pino.music.quantum`. The quantum command changes the entire running
PipeWire graph without restarting it; `auto` releases the forced value.
Use 64 for lower latency if the current project runs without xruns, or 128/256
for more processing headroom. `pino music latency` shows current settings.

For Windows plugins keep full installer folders, including linked libraries.
Declare private files as string paths to keep them out of the Nix store.
Installation checks declared hashes and records successful installs. A changed
post-install hook triggers reinstallation. Link hooks must be repeatable.
Wine installers run with networking disabled. License activation is manual.

### Game performance

`gaming-full` configures MangoHud in `modules/aspects/gaming/full.nix`.
In Steam, open the game's Properties → General → Launch Options and enter
`mangohud %command%`. If launch options already exist, replace only
`%command%` with `mangohud %command%`. Right Shift + F12 toggles the overlay.
It shows FPS, average and 1% low FPS, frame time, CPU/GPU usage and
temperatures where available, RAM and VRAM.

Assetto Corsa setup restores its declared launch options. For a persistent
overlay, add `mangohud` before `%command%` in `pino.assettoCorsa.launchOptions`
and keep the existing Proton and Wine settings.

### Assetto Corsa

Install the game and DLC in Steam, select Proton-GE and launch the original
game once. Close Steam and the game before running `pino os populate`.
Select the game directory and AppID starter in Content Manager. Keep local
archives, activation details, Steam compatdata/244210 and its Documents
symlink target separately if you need to recover saves and settings.

## Backup and recovery

**No personal folders are selected by default.** The external disk holds one
current copy. Keep the Git checkout and any required history separately.

| External path | Contents | Recovery |
| --- | --- | --- |
| `pino/artifacts/` | Declared installers and libraries | Restore, then populate |
| `pino/datasets/` | Explicitly selected personal folders | Restore |
| `pino/bitwarden/vault.encrypted.json` | Portable encrypted personal vault | Provision separately |

Unlock the external disk first. Run as the normal user. Replace /mnt/backup
with its actual mount point. Verify the device with `lsblk -f` because Pino
checks the mount point but cannot identify which disk you intended.

```bash
pino data backup all /mnt/backup --dry-run
pino data backup all /mnt/backup
```

The combined command plans all configured folders together and keeps extra
files. Confirm the file plan, then confirm the Bitwarden export separately.
A dry run never opens the vault. If export fails or is cancelled, completed
file copies remain and the previous vault export is preserved.

```bash
pino data restore all /mnt/backup --dry-run
pino data restore all /mnt/backup
pino os populate
```

Restore leaves local extras alone. Missing installer folders are reported
with exit code 2 while available ones can still be restored. Missing declared
datasets stop the plan. Populate uses local installers and can be repeated
after fixing prerequisites. For installers alone, `pino os populate /mnt/backup`
combines import and application setup. Neither operation installs secrets.

### Select individual categories

```bash
pino data backup artifacts /path/to/disk --dry-run
pino data backup artifacts /path/to/disk
pino data backup artifacts guitar-pro /path/to/disk
pino data backup bitwarden /path/to/disk
pino data backup datasets /path/to/disk
pino data restore datasets documents /path/to/disk
```

Declare datasets explicitly in the host configuration, then rebuild. No personal
dataset is enabled by default. For example, inside a module accepting `config`:

```nix
pino.datasets = {
  documents.target = "${config.pino.user.home}/Documents";
  projects = {
    target = "/data/fast/projects";
    requiredMount = "/data/fast";
    exclude = [ "*/node_modules" "*/.venv" "*/build" ];
  };
};
```

Use directories that actually exist and names that identify their contents;
include the host name when two machines have different datasets. Data goes to
`pino/datasets/<name>/`. Exclusions match relative paths on both sides; an excluded
directory prunes its subtree. Symlinks, special files, overlapping roots and
unreadable directories are refused. Exclude intentional symlinks or declare their
real target separately. These are user-file copies, preserving file modes and
mtimes, not system backups preserving ownership, ACLs or extended attributes.

Dataset backup asks whether to update (keep destination-only files) or mirror
(list their deletion). `--mode update` or `--mode mirror` selects that explicitly.
Artifact backup defaults to update; mirror is opt-in. Missing sources abort a
backup, including mirror, before any copying. Restore/populate only add or update;
they never delete local extras. All conflicts require source/destination selection
before final confirmation. `--dry-run` never prompts or writes; with no explicit
mode it previews update. Empty directory creation/removal is included in the plan.

### Preparing a new external disk

Initialize a whole external disk once. This erases it and creates one LUKS2
partition containing ext4:

```bash
sudo install/encrypted-disk-init.sh /dev/sdX
```

Reconnect and unlock the disk using GNOME Disks or standard LUKS tools.

## Secrets and SSH

All working secrets live in Bitwarden. On a new host, run:

```bash
pino os provision
```

Pino prompts for CLI login on the first run and unlocks the vault on later
runs. There is no shell-session setup command to remember.

Store runtime payloads in uniquely named Secure Notes. VPN, hotspot and Galene
notes contain complete runtime files; Xray and telemt notes contain their `users`
JSON object, merged with public policy at startup. Names use
`pino-<type>-<source>-<destination>` where applicable:

- `pino-vpn-client-re-1-mosk` and `pino-vpn-client-re-1-halos`;
- `pino-vpn-client-la1n-mosk` and `pino-vpn-client-la1n-halos`;
- `pino-vpn-server-mosk` and `pino-vpn-server-halos`;
- `pino-hotspot-re-1` and `pino-hotspot-la1n`;
- `pino-galene-mosk-main`.

For desktop SSH access, use a device-specific Bitwarden SSH Key item named
`pino-ssh-<host>-github` (for example, `pino-ssh-re-1-github`), plus
`pino-ssh-server-mosk` and `pino-ssh-server-halos`. Provision installs their
private keys as `~/.ssh/github`, `mosk`, and `halos` with mode `0600`, and their
public keys beside them with the `.pub` suffix. It verifies each key pair
before writing it. The private keys stay on local disk in plaintext, protected
by Unix file permissions and any disk encryption; using them no longer needs
Bitwarden Desktop or its SSH Agent.

Each aspect declares its Bitwarden item name and destination in its Nix module.
The VPN client aspect declares both VPN connections and the dedicated hotspot
connection. The desktop aspect declares SSH key pairs. After
installing the hotspot file, run
`sudo nmcli connection reload`. Server VPN and Galene aspects declare their
service restarts. Missing or invalid Bitwarden items are reported at the end;
other items still install, and the command exits with an error after the full
run. Rebuild after changing the host's aspect includes so the command uses the new
declarations.

For Clash Mi on either desktop, save the Clash/Mihomo subscription URL as the
entire Notes value of `pino-clashmi-subscription`. After `pino os provision`,
Clash Mi creates or updates the `Pino` profile on its next full launch. Existing
profiles and the current selection are retained. Subscription URLs are private.

These must already exist; provisioning does not generate a new client identity
or register SSH public keys with GitHub. Browser, Steam, Bitwarden Desktop, Codex
and other application sessions are not restored by this command. Local user and
LUKS passwords are entered during installation/unlock, not fetched from the vault.
Server VPN/Galene notes are provisioned on the servers, not onto this desktop.

Bitwarden backup writes `pino/bitwarden/vault.encrypted.json`. It synchronizes the
vault and asks for an export password through the CLI's hidden prompt. Enter
your Bitwarden master password and check your typing: the export password is
not verified against it. The password never appears in process arguments. The command validates a portable
password-encrypted JSON export before atomically replacing the old file (0600).
Cancellation or an invalid export leaves the old backup intact. Save the export
password used for the export; restore by importing the file as Bitwarden JSON into
an account and entering that password. For offline host recovery, run
`pino os provision --from-export /path/to/disk/pino/bitwarden/vault.encrypted.json`.
Enter the export password at the terminal. The command decrypts in memory and
passes the current host's records to the same installer used for online provision.

**Scope:** the export contains active personal vault items. Attachments,
organization-owned items, trash, Sends and account/2FA recovery settings are
excluded; the command reports detected exclusion counts and asks you to accept
that scope. Back up those separately if used. This is not a complete account
backup. See the [Bitwarden CLI export documentation](https://bitwarden.com/help/cli/#export).

## Servers and VPN

### Preparing a VPS

To generate and save missing records directly in Bitwarden, without temporary
export files, log in to the CLI once with `bw login`, then run from this checkout:

```bash
nix run path:.#server-secrets -- mosk --bitwarden
```

This unlocks the vault when necessary, generates a 32-character Galene password
using `bw generate`, saves the `admin` Login as `pino-galene-mosk-admin`, and
creates Secure Notes `pino-galene-mosk-main`, `pino-vpn-server-mosk`,
`pino-xray-mosk` and `pino-telemt-mosk`. The proxy notes contain a `users` JSON
object and a hidden `owner connection URI` field for importing into clients.
Public endpoints are shared with Nix in `hosts/mosk/proxies.json`. Existing
records are never overwritten. Duplicate names, mismatched Login/room passwords,
or an existing room without its Login require manual resolution. Interrupted
runs can be retried: an already-created Login is reused. SSH records are untouched.

For Halos use `halos` instead of `mosk`. Check the endpoint settings in
`hosts/<host>/proxies.json` and verify the host SSH key before remote operations.

To install remotely from a trusted desktop with SSH access, use:

```bash
pino host install mosk root@egrapa.com ~/.ssh/mosk.pub
# If the provider has already booted a NixOS rescue:
pino host rescue mosk root@egrapa.com ~/.ssh/mosk.pub
```

Replace the user and address with those of the new server and verify its SSH
fingerprint. The matching private key must be beside the public key. The local
checkout must be clean and match the pushed `origin/main`. The installer
needs BIOS boot and
`/dev/vda`, which is erased only after the explicit `erase mosk` confirmation.
It provisions the new server by opening a Bitwarden session on the installed host after reboot.
If generated hardware differs, the installed server uses it but no Git commit
or push is made: review and copy its `hosts/mosk/hardware.nix` into the checkout.

To retry provisioning without reinstalling, run `pino host mosk os provision`, or
log in to Bitwarden CLI on the server and run `pino os provision` there.

The `kexec-installer-small` flake package provides an ext4/VFAT installer with
a reduced module set for Halos's QEMU/KVM hardware.
The VPN starts in `private` mode until explicitly changed. Both VPNs currently
use `10.77.0.0/24`; select one full-route desktop connection at a time.

Galene additionally needs TCP/UDP 1194 for TURN and UDP 49152–65535 for media.
Allow these ports both in NixOS and in any provider firewall. Point `egrapa.com`,
`meet.egrapa.com` and `mosk.egrapa.com` at the VPS public IPv4 address. Remove stale
AAAA records if the new VPS has no working IPv6. Use direct DNS for VPN/telemt;
an ordinary HTTP CDN proxy cannot carry their protocols. Telemt binds IPv4 only.
Website/Xray TLS issuance needs public DNS and access to ports 80/443. The FakeTLS
masking domain is `www.microsoft.com`, distinct from the actual proxy endpoint;
it must be reachable from Mosk.

Only credentials are in these notes. Ports, routing and TLS paths are declared in
Nix. Systemd renders private configs below `/run/pino-xray` and `/run/pino-telemt`
from loaded credentials. Both services use dynamic unprivileged users. The
telemt control API is disabled; proxy payload logs and generated links are not
written to the journal. `logs` shows systemd lifecycle events. Neither proxy
starts until its credentials have been provisioned.

To add/revoke access, edit the appropriate `users` object in Bitwarden (distinct
credentials per named user), update that user's hidden URI, then provision the
note again. Preparation preserves existing notes and does not rotate credentials
or refresh existing URIs. When endpoints change, update the shared public manifest
and existing client URIs together.

Pino does **not** back up privileged server state.
Preserve `/var/lib/galene` (including invitations/extra rooms), `/var/lib/pino/vpn`
(selected mode), and `/etc/ssh/ssh_host_*` separately with ownership intact before
erasing a server if those must survive. Otherwise SSH identity changes, VPN mode
returns to its configured default, and runtime Galene invitations are lost.
Bitwarden still restores the declared room and service credentials.

### VPN modes

Desktop AWG connections are listed in each host's `pino.vpn.connections`.
Use a full-tunnel profile for Internet access through the VPN. While connected,
the host blocks ordinary Internet traffic outside the tunnel. With sharing
enabled, an unexpected loss keeps the AP up and blocks client Internet traffic.
Explicit `pino vpn disconnect` releases the guard and keeps the AP in NetworkManager
IPv4 shared mode. Use `pino vpn share stop` to turn the AP off.


Mosk and Halos start in `private` mode. The selected mode survives reboots:

```bash
pino server vpn mode status
pino server vpn mode set private  # server and VPN peers, no Internet exit
pino server vpn mode set egress   # Internet exit only
pino server vpn mode set full     # Internet exit, server, and VPN peers
```

The AmneziaWG configuration lives at `/etc/pino/vpn/awg0.conf` and is normally
provisioned from a uniquely named Bitwarden Secure Note.

After rebuilding the desktop, install its named Xray configuration and connect:

```bash
pino os provision
pino vpn connect xray halos
pino vpn status
pino vpn disconnect
```

`pino os provision` also declares Xray notes for the current hostname
on both Mosk and Halos. `pino vpn list` shows both connection types.
Only one Pino system tunnel is selected at a time: `pino vpn connect awg halos`
selects AWG and `pino vpn connect xray halos` selects Xray. The selected connection
autostarts after reboot; disconnect disables autostart. AWG uses its ordinary
`awg-quick` service. An AWG selection from the old tunnel supervisor is migrated
to the ordinary AWG autostart at boot.

Xray runs a local SOCKS5 proxy on `127.0.0.1:10808`; it does not change system routes.
Select its use from a GNOME session after connecting Xray:

```bash
pino vpn split on        # GNOME system proxy for applications that honor it
pino vpn split chromium  # only Chromium, using the Pino launcher
pino vpn split off       # disable both
```

Completely close and reopen Chromium after changing modes. Chromium SOCKS
applies to TCP URL traffic only. Applications that ignore the GNOME proxy
can still connect directly. Use AWG for system routing.

### Deployment checks

After a change, verify the monitor layouts, Scarlett hot-plug during playback,
and VPN interruption and explicit disconnect with a hotspot client. Check
recovery from the external disk on the target machine before relying on it.

## Development and updates

Run `nix fmt` to format Nix, Shell and Python with nixfmt, shfmt and Ruff.
For a focused edit, pass paths, e.g. `nix fmt -- hosts/re-1/default.nix`.
VS Code uses nixfmt through nixd on save. The shared rules live in
`treefmt.nix`. Check formatting without modifying the checkout with
`nix build --no-link .#checks.x86_64-linux.treefmt`.

From the repository root, enter the C++ development shell with `nix develop .#cpp`.

Open a temporary shell with one or more packages. Use `exit` to return to the original shell.

```bash
pino package jq ripgrep
```

Use Git in `~/nixos-config` for status, pull, and push. Update flake inputs with:

```bash
pino os update
```

Only declarative configuration and public host hardware data belong in this
repository. `.gitignore` rejects common local secret containers, dotenv files,
`Secrets` folders, and Bitwarden exports; inspect `git status` and the staged
diff before every push.

Build with `nh`, review the diff, and confirm activation of the current host with:

```bash
pino os rebuild
```

Use sudo for system administration. Nix daemon trust stays with root. Desktop
sudo requires the user's password. VPS administration uses SSH keys and
passwordless sudo for wheel, with direct root and password SSH login disabled.
