# Pino NixOS

Personal NixOS configurations for [re-1](hosts/re-1/default.nix) (desktop)
and [la1n](hosts/la1n/default.nix) (laptop). [mosk](hosts/mosk/default.nix)
and [halos](hosts/halos/default.nix) are VPS templates.

## Daily use

Run from `~/nixos-config`. Use `--help` at any command level.

| Command | Action |
| --- | --- |
| `pino os rebuild` | Review changes and activate the current host |
| `pino os rebuild-test` | Activate until reboot |
| `pino os generation list` / `switch <id>` | Inspect generations or roll back |
| `pino os update` | Update flake inputs without rebuilding |
| `pino os info` / `pino os top` | Inspect hardware or live resource usage |
| `pino package jq ripgrep` | Open a temporary shell with tools |

## Where to edit

| Path | Purpose |
| --- | --- |
| `hosts/<host>/default.nix` | Den user, aspects and imports |
| `hosts/<host>/{configuration,hardware,storage}.nix` | Machine settings, hardware and mounts |
| [modules/aspects/default.nix](modules/aspects/default.nix) | Aspect registry and dependencies |
| `modules/aspects/<feature>/` | Feature settings and helpers in `scripts/` |
| `modules/core/` | Shared system policy and hardware |
| `modules/pino/` | CLI dispatcher, OS, data, provisioning and remote hosts |
| `pkgs/` · `install/` | Packages and installation tools |

Git must track new files for flake discovery. Register commands under
`pino.subcommands` for generated help and Fish completions. Format with
`nix fmt` and enter the C++ shell with `nix develop .#cpp`.

Set `pino.user.name` before adding a second user. The administrator gets
`wheel`. Desktop sudo requires a password. Nix daemon trust stays with root.
Keep credentials, vault exports and private installers out of Git and the Nix store.

## Backup and recovery

**Personal folders are opt-in.** Declare `pino.datasets` in the host configuration
and rebuild. Use distinct names across hosts sharing a disk.

```nix
pino.datasets.documents.target = "${config.pino.user.home}/Documents";
pino.datasets.projects = {
  target = "/data/fast/projects";
  requiredMount = "/data/fast";
  exclude = [ "*/node_modules" "*/.venv" ];
};
```

Unlock the disk, verify its mount with `lsblk -f` and replace `/mnt/backup` below.
Run as the normal user. The disk holds **one current copy**. Keep history separately.

### Back up

```bash
pino data backup all /mnt/backup --dry-run
pino data backup all /mnt/backup
```

`all` updates installers in `pino/artifacts/` and personal files in `pino/datasets/`,
keeping destination extras. The dry run skips the vault. Separate backups
of `artifacts` or `datasets` support `--mode mirror`,
which **deletes destination-only files**. Exclude symlinks or back up their targets.
File copies preserve modes and timestamps only.

Confirm the Bitwarden export separately. Keep the export password safe.
Cancellation preserves the previous export and completed file copies.
Back up attachments, organization items, trash, Sends and 2FA recovery data separately.

### Restore after installation

```bash
pino data restore all /mnt/backup --dry-run
pino data restore all /mnt/backup
pino os populate
pino os provision
```

Restore keeps local extras. Missing datasets stop the plan. Missing installers
allow partial recovery with exit code 2. `populate` installs from local files.
For installers alone, use `pino os populate /mnt/backup`.

`provision` reads the current host's Bitwarden items. For offline recovery,
replace the final command with the following and enter the export password.

```bash
pino os provision --from-export /mnt/backup/pino/bitwarden/vault.encrypted.json
```

SSH private keys are stored locally in plaintext with mode `0600`.
Register public keys separately. After provisioning hotspot settings, run
`sudo nmcli connection reload`. Application sessions and licenses require manual setup.

## Installation

Boot a NixOS installer with Git, then identify disks by model and serial number.

```bash
git clone https://github.com/egraPA006/nixos-config.git
cd nixos-config
lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
```

**Replace every device placeholder and choose one command.** Fresh installs
erase all selected disks. On re-1 the order is system, fast, slow.
`--keep-data` still erases the system disk and requires existing ext4 data
partitions and filesystems labelled `pino-fast` and `pino-slow`.

| Install | Command |
| --- | --- |
| Desktop, keep data disks | `sudo install/install.sh re-1 --disk /dev/system --disk /dev/fast --disk /dev/slow --keep-data` |
| Desktop, erase all three disks | `sudo install/install.sh re-1 --disk /dev/system --disk /dev/fast --disk /dev/slow` |
| Laptop, LUKS2 root | `sudo install/install.sh la1n --disk /dev/laptop` |

For manual mounts, prepare `/mnt` and omit `--disk`. To reinstall the system
and bootloader on mounted filesystems without repartitioning, use
`sudo install/install.sh repair <host>`. Reboot and [restore](#restore-after-installation).

For a **new backup disk only**, `sudo install/encrypted-disk-init.sh /dev/sdX`
erases the entire device and creates LUKS2 with ext4.

## Desktop

- **Displays on re-1** — Super+Ctrl+1/2/3 selects HP, both or TV
  (`pino monitor single|dual|tv`). HP uses 100% scaling and TV 200%.
  Point at the destination screen, press Super+P, choose a window with
  arrows and press Enter. Escape cancels. Pull Window targets GNOME Shell 51.
- **Steam on re-1** — Restart Steam after rebuilding. Games start with GameMode
  and MangoHud. Right Shift+F12 toggles the hidden overlay. Check `gamemoded -s`
  during and after a game. If Steam bypasses the undocumented `STEAM_GAME_LAUNCH_SHELL`
  hook, use `gamemoderun mangohud %command%` in launch options.
- **Assetto Corsa** — Install the game and DLC, launch once with Proton-GE,
  then quit Steam before `pino os populate`. Select the game folder and AppID
  starter in Content Manager. Back up compatdata/244210 and the Documents target.
- **MOZA R5 with stock ES on re-1** — Park and quit Boxflat before using
  `pino wheel street` (EVO 1080°), `gt` (AC 900°), `drift` (AC 900°) or
  `rally` (540°). Match the steering lock in the game manually. `pino wheel list`
  works offline. `pino wheel status` reads the base. Switching enables hands-off
  protection with ES inertia 1550 and preserves torque and game FFB strength.
  Activation only prepares writable **Pino R5** presets in Boxflat. Local edits
  are preserved there. The CLI uses the [declared profiles](modules/aspects/simracing/default.nix).
- **Music** — In REAPER select JACK, two inputs and outputs, mono Input 2
  and record monitoring for the Scarlett Solo. `pino music latency 64` changes
  the whole PipeWire graph. Use `auto` to reset. On la1n use `pino music nam Clean`.

## Servers and VPN

Review disk layout, DNS, SSH fingerprints, keys and peers before reuse.
Remote installation requires a clean checkout matching `origin/main`, BIOS
and a matching private key beside the public key. **It erases /dev/vda.**
Preserve `/var/lib/galene`, `/var/lib/pino/vpn` and `/etc/ssh/ssh_host_*`
separately with ownership intact.

```bash
bw login
nix run path:.#server-secrets -- mosk --bitwarden
pino host install mosk root@address ~/.ssh/mosk.pub
```

Use `rescue` instead of `install` from an existing NixOS rescue.
Retry credentials with `pino host mosk os provision`. Review generated
`hardware.nix` before committing. Server SSH uses keys and wheel has passwordless sudo.

- `pino server vpn mode set private|egress|full` selects peers only, Internet
  only or both. The default is private. The selection survives reboot.
- `pino vpn connect awg halos` routes system traffic. A tunnel failure blocks
  shared Internet access. Explicit `pino vpn disconnect` releases the guard
  and leaves the hotspot running. Stop it with `pino vpn share stop`.
- `pino vpn connect xray halos` starts SOCKS5 on `127.0.0.1:10808`.
  Use `pino vpn split on|chromium|off` and restart Chromium. Apps that
  ignore proxy settings can connect directly.
- Only one connection is selected. It autostarts until `pino vpn disconnect`.
