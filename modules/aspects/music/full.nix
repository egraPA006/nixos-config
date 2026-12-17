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
    exec ${pkgs.python3}/bin/python3 ${./scripts/reaper-connect.py} ${connectionConfig} "$@"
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

    export PATH=${
      lib.makeBinPath [
        wine
        offlineWine
        pkgs.yabridgectl
        pkgs.coreutils
        pkgs.bubblewrap
        pkgs.innoextract
        pkgs.winetricks
      ]
    }:"$PATH"
    ${builtins.readFile ./scripts/plugins.sh}

    prepare
    install_dependencies ${lib.escapeShellArgs declaredDependencies}
    failed=0
    ${declaredInstallers}
    ${pkgs.yabridgectl}/bin/yabridgectl sync || failed=1
    exit "$failed"
  '';
in
{
  imports = [ ./full-options.nix ];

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
