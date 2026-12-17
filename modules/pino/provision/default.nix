{
  config,
  lib,
  pkgs,
  ...
}:
let
  secretType = lib.types.submodule {
    options = {
      item = lib.mkOption {
        type = lib.types.str;
        description = "Bitwarden Secure Note name";
      };
      target = lib.mkOption {
        type = lib.types.str;
        description = "Absolute destination path";
      };
      units = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Systemd units to restart after installation";
      };
    };
  };
  secrets = config.pino.provision.secrets;
  sshKeys = config.pino.provision.sshKeys;
  userSecrets = config.pino.provision.userSecrets;
  installCommands =
    lib.concatMapStringsSep "\n" (
      key:
      "provision_step ${lib.escapeShellArg key.item} install_ssh_key ${lib.escapeShellArg key.item} ${lib.escapeShellArg key.target}"
    ) sshKeys
    + "\n"
    + lib.concatMapStringsSep "\n" (
      secret:
      "provision_step ${lib.escapeShellArg secret.item} install_note ${
        lib.concatStringsSep " " (
          map lib.escapeShellArg (
            [
              secret.item
              secret.target
            ]
            ++ secret.units
          )
        )
      }"
    ) secrets
    + "\n"
    + lib.concatMapStringsSep "\n" (
      secret:
      "provision_step ${lib.escapeShellArg secret.item} install_user_note ${lib.escapeShellArg secret.item} ${lib.escapeShellArg secret.target}"
    ) userSecrets;
  provisionScript =
    builtins.replaceStrings
      [ "@declaredCount@" "@declaredSecrets@" "@configDir@" "@cmp@" ]
      [
        (toString (builtins.length secrets + builtins.length sshKeys + builtins.length userSecrets))
        installCommands
        (lib.escapeShellArg config.pino.configDir)
        "${pkgs.diffutils}/bin/cmp"
      ]
      (builtins.readFile ./bitwarden.sh);
  provisionSend = pkgs.writeShellScript "pino-provision-send-internal" provisionScript;
  decryptor = pkgs.fetchFromGitHub {
    owner = "eliobou";
    repo = "BitwardenJsonDecrypt";
    rev = "71328193495b5e633734313b2f9244fc342c5f73";
    hash = "sha256-e29tq7AJ6A0gFqyBP65LCWSHbjlAQO+SV/k1pWICKLc=";
  };
  python = pkgs.python3.withPackages (p: [
    p.cryptography
    p.argon2-cffi
  ]);
  names = pkgs.writeText "provision-item-names.json" (
    builtins.toJSON (map (s: s.item) (secrets ++ userSecrets ++ sshKeys))
  );
in
{
  options.pino.provision.secrets = lib.mkOption {
    type = lib.types.listOf secretType;
    default = [ ];
    description = "Runtime files installed locally from Bitwarden for active profiles";
  };
  options.pino.provision.userSecrets = lib.mkOption {
    type = lib.types.listOf secretType;
    default = [ ];
    description = "Runtime secret files owned by the local user";
  };
  options.pino.provision.sshKeys = lib.mkOption {
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          item = lib.mkOption {
            type = lib.types.str;
            description = "Bitwarden SSH Key item name";
          };
          target = lib.mkOption {
            type = lib.types.str;
            description = "Private key path below ~/.ssh";
          };
        };
      }
    );
    default = [ ];
    description = "SSH key pairs installed locally from Bitwarden";
  };

  config = {
    _module.args.pinoProvisionSend = provisionSend;
    environment.systemPackages = [ pkgs.bitwarden-cli ];

    pino.subcommands.os.commands.provision = {
      description = "Install this host's declared Bitwarden secrets and SSH keys";
      usage = "[--from-export vault.encrypted.json]";
      helpText = ''
        Store each complete runtime file in a uniquely named Bitwarden Secure Note.
        Pino prompts for Bitwarden login or unlock when needed, syncs before
        reading an item, and never
        writes secret contents to a temporary file. Installs every secret and SSH
        key pair declared by active profiles on this host.
        It continues past individual failures and reports them at the end.
      '';
      script = ''
        if [ "$#" -eq 0 ]; then
          exec ${provisionSend} install
        elif [ "$#" -eq 2 ] && [ "$1" = --from-export ]; then
          export PYTHONPATH=${decryptor}
          exec ${python}/bin/python3 ${./provision-export.py} "$2" ${names} ${provisionSend}
        fi
        echo "Usage: pino os provision [--from-export vault.encrypted.json]" >&2
        exit 1
      '';
    };
  };
}
