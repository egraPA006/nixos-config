# Shared low-latency audio base: imported by music-lite and music-full.

{ config, pkgs, ... }:
{
  imports = [ ./base-options.nix ];

  pino.subcommands.music = {
    description = "Launch audio tools and adjust PipeWire latency";
    commands.latency = {
      description = "Show or set the PipeWire quantum in samples";
      usage = "[32|64|128|256|512|1024|auto]";
      script = ''
        case "$*" in
          "") exec ${pkgs.pipewire}/bin/pw-metadata -n settings ;;
          auto) samples=0 ;;
          32|64|128|256|512|1024) samples="$1" ;;
          *) echo "Use a supported sample count or auto." >&2; exit 1 ;;
        esac
        exec ${pkgs.pipewire}/bin/pw-metadata -n settings 0 clock.force-quantum "$samples"
      '';
    };
  };

  services.pipewire.extraConfig.pipewire."10-realtime" = {
    "context.properties" = {
      "default.clock.rate" = 48000;
      "default.clock.quantum" = config.pino.music.quantum;
      "default.clock.min-quantum" = 32;
    };
  };

  security.pam.loginLimits = [
    {
      domain = "@audio";
      item = "rtprio";
      type = "-";
      value = "99";
    }
    {
      domain = "@audio";
      item = "memlock";
      type = "-";
      value = "unlimited";
    }
  ];

  users.users.${config.pino.user.name}.extraGroups = [ "audio" ];
}
