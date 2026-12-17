{ config, pkgs, ... }:

let
  gameShell = pkgs.writeShellScript "steam-game-shell" ''
    # Steam can pass a single command string without the shell's -c flag.
    if [[ $# == 1 ]]; then
      set -- -c "$1"
    fi
    exec ${config.programs.gamemode.package}/bin/gamemoderun ${pkgs.mangohud}/bin/mangohud /bin/sh "$@"
  '';
in
{
  services.udev.packages = [ pkgs.boxflat ];
  users.users.${config.pino.user.name}.extraGroups = [ "gamemode" ];

  home-manager.users.${config.pino.user.name} = { lib, ... }: {
    xdg.configFile."MangoHud/MangoHud.conf".text = ''
      position=top-left
      font_size=23
      background_alpha=0.4
      no_display
      toggle_hud=Shift_R+F12

      gpu_stats
      gpu_temp
      gpu_core_clock
      gpu_power
      throttling_status
      cpu_stats
      cpu_temp
      cpu_mhz
      vram
      ram
      fps
      fps_metrics=avg,0.01
      frametime
      frame_timing
      gamemode
      wine
      engine_version
    '';

    home.activation.boxflatRulesVersion = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      settings="$HOME/.config/boxflat/settings.yml"
      ${pkgs.coreutils}/bin/mkdir -p -m 0700 "$HOME/.config/boxflat"
      if [ -f "$settings" ]; then
        if ${pkgs.gnugrep}/bin/grep -q '^rules-version:' "$settings"; then
          ${pkgs.gnused}/bin/sed -i 's/^rules-version:.*/rules-version: 2/' "$settings"
        else
          printf '\nrules-version: 2\n' >> "$settings"
        fi
      else
        printf 'rules-version: 2\n' | ${pkgs.coreutils}/bin/install -m 0600 /dev/stdin "$settings"
      fi
    '';
  };
  programs.gamescope = {
    capSysNice = true;
  };

  programs.steam = {
    remotePlay.openFirewall = true;
    gamescopeSession = {
      args = [
        "--force-grab-cursor"
      ];
    };
    extraCompatPackages = with pkgs; [ proton-ge-bin ];
    package = pkgs.steam.override {
      extraEnv = {
        PROTON_ENABLE_WAYLAND = "1";
        STEAM_GAME_LAUNCH_SHELL = "${gameShell}";
      };
    };
  };

  # GameMode defaults to the performance governor and restores the previous one.
  programs.gamemode.settings.general.renice = 10;

  environment.systemPackages = with pkgs; [
    gamescope-wsi
    lutris
    protontricks
    r2modman
    boxflat
  ];
}
