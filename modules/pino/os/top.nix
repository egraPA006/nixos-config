{
  config,
  lib,
  pkgs,
  ...
}:
let
  nvidia = builtins.elem "nvidia" config.services.xserver.videoDrivers;
  # Add the driver search path so btop can load NVML at runtime.
  btop = if nvidia then pkgs.btop.override { cudaSupport = true; } else pkgs.btop;
in
{
  pino.subcommands.os.commands.top = {
    description = "Show CPU, GPU, memory and process activity";
    script =
      lib.optionalString nvidia ''
        # Seed the layout once so later changes in btop remain writable.
        dir="''${XDG_CONFIG_HOME:-$HOME/.config}/btop"
        if [[ ! -e "$dir/btop.conf" ]]; then
          mkdir -p "$dir"
          (set -C; echo 'shown_boxes = "cpu mem net proc gpu0"' > "$dir/btop.conf")
        fi
      ''
      + "exec ${btop}/bin/btop";
  };
}
