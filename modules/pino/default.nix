{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.pino;

  commandType = lib.types.submodule (
    { ... }: {
      options = {
        description = lib.mkOption {
          type = lib.types.str;
          description = "One-line command description";
        };
        usage = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Arguments shown after the command path in generated help";
        };
        helpText = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = "Additional help shown after generated usage and child commands";
        };
        script = lib.mkOption {
          type = lib.types.nullOr lib.types.lines;
          default = null;
          description = "Bash handler receiving arguments remaining after this command path";
        };
        runWithoutArgs = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Run this node's own handler when invoked without arguments.";
        };
        commands = lib.mkOption {
          type = lib.types.attrsOf commandType;
          default = { };
          description = "Nested subcommands; metadata-only leaves delegate to the nearest handler";
        };
        fishCompletions = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = "Additional Fish completions for dynamic arguments";
        };
      };
    }
  );

  root = {
    description = "System CLI";
    usage = "";
    helpText = "";
    script = null;
    runWithoutArgs = false;
    commands = cfg.subcommands;
    fishCompletions = "";
  };

  commandManifest = path: node: {
    inherit (node)
      description
      usage
      helpText
      runWithoutArgs
      ;
    commands = lib.mapAttrs (name: commandManifest (path ++ [ name ])) node.commands;
    handler =
      if node.script == null then
        null
      else
        pkgs.writeShellScript "pino-${lib.concatStringsSep "-" path}" ''
          set -euo pipefail
          run() {
            ${node.script}
          }
          run "$@"
        '';
  };
  manifest = pkgs.writeText "pino-commands.json" (builtins.toJSON (commandManifest [ ] root));

  completionForNode =
    path: node:
    let
      names = builtins.attrNames node.commands;
      pathArgs = lib.concatStringsSep " " (map lib.escapeShellArg path);
      completionsAt =
        condition:
        lib.concatMapStringsSep "\n" (
          name:
          "complete -c pino -f -n '${condition}' -a '${name}' -d '${
            builtins.replaceStrings [ "'" ] [ "'\\''" ] node.commands.${name}.description
          }'"
        ) names;
      own = lib.concatMapStringsSep "\n" (name: completionsAt name) [ "__fish_pino_at_path ${pathArgs}" ];
      help = "complete -c pino -f -n '__fish_pino_at_path ${pathArgs}' -a help -d 'Show help'";
      nested = lib.concatMapStringsSep "\n" (
        name: completionForNode (path ++ [ name ]) node.commands.${name}
      ) names;
    in
    lib.concatStringsSep "\n" [
      own
      help
      node.fishCompletions
      nested
    ];

  pinoFish = pkgs.writeTextFile {
    name = "pino-fish-completions";
    destination = "/share/fish/vendor_completions.d/pino.fish";
    text = ''
      # Generated from the recursive pino command registry.
      function __fish_pino_at_path
        set -l tokens (commandline -opc)
        set -e tokens[1]
        test (count $tokens) -eq (count $argv); or return 1
        for index in (seq 1 (count $argv))
          test "$tokens[$index]" = "$argv[$index]"; or return 1
        end
      end

      complete -c pino -f
      ${completionForNode [ ] root}
    '';
  };

  pino = pkgs.writeShellApplication {
    name = "pino";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      jq
    ];
    text = ''exec ${pkgs.python3}/bin/python3 ${./pino.py} ${manifest} "$@"'';
  };
in
{
  imports = [
    ./data
    ./os
    ./package.nix
    ./provision
  ];

  options.pino.subcommands = lib.mkOption {
    type = lib.types.attrsOf commandType;
    default = { };
    description = "Recursive Pino command tree contributed by NixOS modules";
  };

  config.environment.systemPackages = [
    pino
    pinoFish
  ];
}
