{
  config,
  lib,
  pkgs,
  ...
}:
let
  osScript =
    builtins.replaceStrings
      [ "@configDir@" "@pinoUser@" "@runuser@" ]
      [
        (lib.escapeShellArg config.pino.configDir)
        (lib.escapeShellArg config.pino.user.name)
        "${pkgs.util-linux}/bin/runuser"
      ]
      (builtins.readFile ./os.sh);
in
{
  imports = [
    ./populate.nix
    ./repository.nix
    ./top.nix
  ];

  programs.nh = {
    enable = true;
    flake = config.pino.configDir;
  };

  pino.subcommands = {
    os = {
      description = "Install, populate and maintain this machine";
      commands = {
        rebuild.description = "Confirm, rebuild, and switch the flake";
        rebuild-test.description = "Build and activate until the next reboot";
        update.description = "Update flake inputs without rebuilding";
        generation = {
          description = "List, activate, and clean system generations";
          commands = {
            list.description = "List system generations";
            switch = {
              description = "Select and activate a system generation";
              usage = "[generation]";
            };
            clean.description = "Keep current and previous; collect the rest";
          };
        };
        info = {
          description = "Show system info with Pino art";
          helpText = ''
            pino os info — neofetch-style system info with Pino art
              Art source: modules/pino/os/pino-art.sh  (paste any chafa printf here)
          '';
          script = ''
            mapfile -t _art < <(
            ${builtins.readFile ./pino-art.sh}
            )
          ''
          + builtins.readFile ./pino-info.sh;
        };
      };
      helpText = ''
        Rebuild and generation operations are interactive. Generation switching
        activates the selected system profile generation directly and does not
        evaluate a legacy NIX_PATH configuration. Root invocations delegate to
        the configured Pino user and elevate only the system mutation itself.
      '';
      script = osScript;
    };
  };
}
