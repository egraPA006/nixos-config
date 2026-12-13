# Full music production: Reaper, Wine and yabridge.
{
  config,
  lib,
  pkgs,
  wrapperLib,
  ...
}:
let
  cfg = config.pino.musicFull;
  user = config.pino.user;
  installersDir = "${cfg.localDir}/installs";
  pluginsDir = "${cfg.localDir}/plugins/win";
  # Match the Wine version used to build and run nixpkgs' yabridge.
  wine = pkgs.wineWow64Packages.yabridge;
  reaperPackage = pkgs.reaper.override { jackLibrary = pkgs.pipewire.jack; };
  reaperMcp = pkgs.callPackage ../../../pkgs/reaper-mcp.nix { };
  connectionConfig = pkgs.writeText "reaper-connections.json" (builtins.toJSON cfg.connections);
  connectReaper = pkgs.writeShellScript "reaper-connect" ''
    export PATH=${lib.makeBinPath [ pkgs.pipewire ]}:"$PATH"
    exec ${pkgs.python3}/bin/python3 ${../../../scripts/reaper-connect.py} ${connectionConfig} "$@"
  '';
  offlineWine = pkgs.writeShellScriptBin "music-wine-offline" ''
    # Plain bind mounts are nodev; Wine needs GPU devices for plugin editors.
    exec ${pkgs.bubblewrap}/bin/bwrap --unshare-net --bind / / --dev-bind /dev /dev -- ${wine}/bin/wine "$@"
  '';
  reaper = wrapperLib.wrapPackage {
    inherit pkgs;
    package = reaperPackage;
    appendFlag = [ "${reaperMcp}/share/reaper-mcp/reaper_mcp_bridge.lua" ];
    env = {
      WINEPREFIX = cfg.winePrefix;
      WINELOADER = "${offlineWine}/bin/music-wine-offline";
      WINESERVER = "${wine}/bin/wineserver";
      YABRIDGE_NO_WATCHDOG = "1";
    };
    envDefault.PIPEWIRE_LATENCY = "${toString config.pino.music.quantum}/48000";
  };
  declaredDependencies = lib.unique (
    lib.concatMap (plugin: plugin.winetricks) (lib.attrValues cfg.windowsPlugins)
  );
  dependencyCommands = lib.concatMapStringsSep "\n" (
    verb: "${pkgs.winetricks}/bin/winetricks -q ${lib.escapeShellArg verb} || return 1"
  ) declaredDependencies;
  installers = lib.mapAttrsToList (name: plugin: { inherit name plugin; }) cfg.windowsPlugins;
  orderedInstallers =
    lib.filter (item: item.plugin.method != "link") installers
    ++ lib.filter (item: item.plugin.method == "link") installers;
  declaredInstallers = lib.concatStringsSep "\n" (
    map (
      { name, plugin }:
      let
        hook =
          if plugin.postInstall == "" then
            ""
          else
            pkgs.writeShellScript "music-plugin-post-install" ''
              set -euo pipefail
              ${plugin.postInstall}
            '';
        # Preserve existing install stamps when no hook was added.
        signatureConfig =
          if plugin.postInstall == "" then builtins.removeAttrs plugin [ "postInstall" ] else plugin;
        arguments = [
          name
          plugin.installer
          (if plugin.sha256 == null then "" else plugin.sha256)
          (builtins.hashString "sha256" (builtins.toJSON signatureConfig))
          plugin.method
          hook
        ]
        ++ (
          if plugin.method == "wine" then
            plugin.args
          else
            lib.concatLists (
              lib.mapAttrsToList (source: target: [
                source
                target
              ]) (if plugin.method == "link" then plugin.links else plugin.extractedFiles)
            )
        );
      in
      ''
        install_declared ${lib.escapeShellArgs arguments} || failed=1
      ''
    ) orderedInstallers
  );
  installPlugins = pkgs.writeShellScript "install-music-plugins" ''
    set -euo pipefail
    WINE_PREFIX="${cfg.winePrefix}"
    INSTALLERS="${installersDir}"
    WIN_PLUGINS="${pluginsDir}"
    STAMPS="${cfg.localDir}/installed"

    export WINEPREFIX="$WINE_PREFIX"
    export WINE=${wine}/bin/wine
    export WINESERVER=${wine}/bin/wineserver

    prepare() {
      mkdir -p "$WINE_PREFIX" "$INSTALLERS" "$WIN_PLUGINS" "$STAMPS" || return 1
      if [ ! -f "$WINE_PREFIX/system.reg" ]; then
        echo "Initializing Wine prefix: $WINE_PREFIX"
        mkdir -p "$WINE_PREFIX"
        ${wine}/bin/wineboot --init || return 1
      fi
      for plugin_dir in \
        "$WIN_PLUGINS" \
        "$WINE_PREFIX/drive_c/Program Files/Steinberg/VstPlugins" \
        "$WINE_PREFIX/drive_c/Program Files/VstPlugins" \
        "$WINE_PREFIX/drive_c/Program Files/Common Files/VST3" \
        "$WINE_PREFIX/drive_c/Program Files/Common Files/CLAP"; do
        mkdir -p "$plugin_dir" || return 1
        if ! ${pkgs.yabridgectl}/bin/yabridgectl list 2>/dev/null | grep -Fq "$plugin_dir"; then
          ${pkgs.yabridgectl}/bin/yabridgectl add "$plugin_dir" || return 1
        fi
      done
    }

    run_installer() {
      local installer="$1"
      case "''${installer,,}" in
        *.exe) ${offlineWine}/bin/music-wine-offline "$installer" "''${@:2}" ;;
        *.msi) ${offlineWine}/bin/music-wine-offline msiexec /i "$installer" "''${@:2}" ;;
        *) echo "Unsupported installer: $installer (expected .exe or .msi)" >&2; return 1 ;;
      esac
    }

    install_extracted() (
      local installer="$1" work source target
      shift
      [ "$#" -gt 0 ] || { echo "No extracted files declared" >&2; exit 1; }
      work=$(${pkgs.coreutils}/bin/mktemp -d) || exit 1
      trap '${pkgs.coreutils}/bin/rm -rf "$work"' EXIT
      ${pkgs.bubblewrap}/bin/bwrap --unshare-net --bind / / -- \
        ${pkgs.innoextract}/bin/innoextract --extract --exclude-temp --silent --output-dir "$work" "$installer" || exit 1
      while [ "$#" -ge 2 ]; do
        source="$work/$1"
        target="$WINE_PREFIX/$2"
        shift 2
        if [ -d "$source" ]; then
          ${pkgs.coreutils}/bin/mkdir -p "$target" || exit 1
          ${pkgs.coreutils}/bin/cp -a "$source/." "$target/" || exit 1
        elif [ -f "$source" ]; then
          ${pkgs.coreutils}/bin/install -Dm644 "$source" "$target" || exit 1
        else
          echo "Missing file in Inno Setup archive: $source" >&2
          exit 1
        fi
      done
      [ "$#" -eq 0 ]
    )

    install_links() {
      local directory="$1" source target
      shift
      [ "$#" -gt 0 ] || { echo "No links declared" >&2; return 1; }
      while [ "$#" -ge 2 ]; do
        source="$directory/$1"
        target="$WINE_PREFIX/$2"
        shift 2
        [ -e "$source" ] || { echo "Missing saved content: $source" >&2; return 1; }
        if [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
          continue
        fi
        if [ -e "$target" ] || [ -L "$target" ]; then
          echo "Destination already exists: $target" >&2
          return 1
        fi
        mkdir -p "$(dirname "$target")" || return 1
        ln -s "$source" "$target" || return 1
      done
      [ "$#" -eq 0 ]
    }

    install_dependencies() {
      :
      ${lib.optionalString (declaredDependencies != [ ]) ''
        local installed_verbs probe verb missing=0
        if ! probe=$(${wine}/bin/wine cmd.exe /c exit 2>&1); then
          if printf '%s\n' "$probe" | grep -q 'version mismatch'; then
            echo "Wine was updated while its old server was running." >&2
            echo "Close Wine applications and restart the session, then retry populate." >&2
          else
            printf '%s\n' "$probe" >&2
          fi
          return 1
        fi
        installed_verbs=$(${pkgs.winetricks}/bin/winetricks list-installed 2>/dev/null) || installed_verbs=""
        for verb in ${lib.escapeShellArgs declaredDependencies}; do
          if ! printf '%s\n' "$installed_verbs" | grep -Fxq "$verb"; then
            missing=1
            break
          fi
        done
        [ "$missing" -eq 0 ] && return 0
        ${dependencyCommands}
        ${wine}/bin/wineserver -k || return 1
        ${pkgs.coreutils}/bin/timeout 30 ${wine}/bin/wineserver -w || return 1
      ''}
    }

    install_declared() {
      local name="$1" filename="$2" expected="$3" signature="$4" method="$5" hook="$6"
      shift 6
      local installer="$INSTALLERS/$filename"
      if [ "$method" = link ]; then
        [ -d "$installer" ] || { echo "Missing saved content for $name: $installer" >&2; return 1; }
        install_links "$installer" "$@" || return 1
        run_post_install "$hook" "$name" "$installer" || return 1
        echo "Linked: $name"
        return 0
      fi
      local stamp="$STAMPS/$(printf '%s' "$name" | ${pkgs.coreutils}/bin/sha256sum | cut -d' ' -f1)"
      [ -f "$installer" ] || { echo "Missing installer for $name: $installer" >&2; return 1; }
      local actual
      actual=$(${pkgs.coreutils}/bin/sha256sum "$installer") || return 1
      actual="''${actual%% *}"
      if [ -n "$expected" ] && [ "$actual" != "$expected" ]; then
        echo "Checksum mismatch for $name: $installer" >&2
        return 1
      fi
      if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$signature $actual" ]; then
        echo "Already installed: $name"
        return 0
      fi
      echo "Installing: $name"
      case "$method" in
        wine) run_installer "$installer" "$@" || return 1 ;;
        innoextract) install_extracted "$installer" "$@" || return 1 ;;
        *) echo "Unsupported installation method: $method" >&2; return 1 ;;
      esac
      run_post_install "$hook" "$name" "$(dirname "$installer")" || return 1
      printf '%s %s\n' "$signature" "$actual" > "$stamp"
    }

    run_post_install() {
      [ -n "$1" ] || return 0
      echo "Post-install: $2"
      PLUGIN_NAME="$2" INSTALLER_DIR="$3" "$1" || {
        echo "Post-install failed: $2" >&2
        return 1
      }
    }

    prepare
    install_dependencies
    failed=0
    ${declaredInstallers}
    ${pkgs.yabridgectl}/bin/yabridgectl sync || failed=1
    exit "$failed"
  '';
in
{
  imports = [ ./music-full-options.nix ./music-base.nix ];

  config = {
    systemd.user.services.reaper-routing = {
      description = "Route REAPER to the guitar interface or the default output";
      after = [ "wireplumber.service" ];
      wantedBy = [ "pipewire.service" ];
      partOf = [ "pipewire.service" ];
      serviceConfig = {
        ExecStart = "${connectReaper} --watch";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
    pino.artifacts.music-full.target = installersDir;
    pino.populate.steps.music-full = {
      command = [ (toString installPlugins) ];
      requiresSession = true;
      requiredMount = config.pino.artifacts.music-full.requiredMount;
      prerequisite = ''
        missing=0
        ${lib.concatMapStringsSep "\n" ({ name, plugin }: ''
          if [ ! -e ${lib.escapeShellArg "${installersDir}/${plugin.installer}"} ]; then
            printf '%s\n' ${lib.escapeShellArg "Restore installer for ${name}: ${installersDir}/${plugin.installer}"}
            missing=1
          fi
        '') installers}
        if [ "$missing" -ne 0 ]; then exit 2; fi
      '';
    };
    environment.systemPackages = with pkgs; [
      reaper
      surge-xt
      drumgizmo
      yabridge
      yabridgectl
      (lib.lowPrio wine)
      winetricks
      carla
    ];

    home-manager.users.${user.name} = { config, ... }: {
      programs.codex.settings.mcp_servers.reaper = lib.mkIf config.programs.codex.enable {
        command = "${reaperMcp}/bin/twelvetake-reaper-mcp";
        required = false;
        default_tools_approval_mode = "writes";
      };
      xdg.configFile."REAPER/Effects/TwelveTake/twelvetake_mcp_analyzer.jsfx".source =
        "${reaperMcp}/share/reaper-mcp/twelvetake_mcp_analyzer.jsfx";
      xdg.desktopEntries.cockos-reaper = {
        name = "REAPER";
        comment = "REAPER";
        exec = "${reaper}/bin/reaper %F";
        icon = "cockos-reaper";
        categories = [
          "Audio"
          "Video"
          "AudioVideo"
          "AudioVideoEditing"
          "Recorder"
        ];
        mimeType = [
          "application/x-reaper-project"
          "application/x-reaper-project-backup"
          "application/x-reaper-theme"
        ];
      };
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.localDir} 0755 ${user.name} users -"
      "d ${installersDir} 0755 ${user.name} users -"
      "d ${cfg.localDir}/plugins 0755 ${user.name} users -"
      "d ${pluginsDir} 0755 ${user.name} users -"
    ];

    pino.subcommands.music.commands.reaper = {
      description = "Launch REAPER with the host audio settings";
      usage = "[project]";
      script = ''exec ${reaper}/bin/reaper "$@"'';
    };
  };
}
