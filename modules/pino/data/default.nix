{ config, pkgs, ... }:
let
  manifest = pkgs.writeText "pino-backup.json" (
    builtins.toJSON {
      groups = { inherit (config.pino) artifacts datasets; };
      vault = ./backup-bitwarden.py;
    }
  );
  all = operation: ''
    export PATH=${pkgs.bitwarden-cli}/bin:"$PATH"
    exec ${pkgs.python3}/bin/python3 ${./data_sync.py} ${manifest} ${operation} "$@"
  '';
in
{
  imports = [
    ./artifacts.nix
    ./bitwarden-backup.nix
    ./datasets.nix
  ];

  pino.subcommands.data = {
    description = "Back up and restore data on an unlocked external disk";
    commands.backup = {
      description = "Preview and update backups";
      commands.all = {
        description = "Update declared folders, then export Bitwarden separately";
        usage = "<mount-point> [--dry-run]";
        helpText = "Keeps extra files. Dry runs skip vault access. File copies remain if the export fails.";
        script = all "backup";
      };
    };
    commands.restore = {
      description = "Preview and restore installers or personal data";
      commands.all = {
        description = "Restore declared folders without installing apps or secrets";
        usage = "<mount-point> [--dry-run]";
        helpText = "Use pino os populate for applications and pino os provision for credentials.";
        script = all "restore";
      };
    };
  };
}
