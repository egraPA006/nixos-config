{ pkgs, ... }:
{
  pino.subcommands.os.commands.top = {
    description = "Show CPU, GPU, memory and process activity";
    script = ''exec ${pkgs.btop}/bin/btop'';
  };
}
