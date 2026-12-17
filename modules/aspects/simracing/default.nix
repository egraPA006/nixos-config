{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Full rotation in degrees, effects in percent. Boxflat stores half angles
  # and tenths for some sliders (panels/base.py in Boxflat 1.37).
  preset =
    {
      degrees,
      speed,
      damper,
      friction,
      inertia ? 100,
      damping ? 0,
      trigger ? 90,
    }:
    {
      base = {
        protection = 1;
        natural-inertia = 1550; # Physical stock ES rim, independent of the FFB effect below.
        limit = builtins.div degrees 2;
        max-angle = builtins.div degrees 2;
        spring = 0;
        speed = speed * 10;
        damper = damper * 10;
        friction = friction * 10;
        inertia = inertia * 10;
        speed-damping = damping;
        speed-damping-point = trigger;
      };
    };
  profiles = {
    # EVO R5 baseline. Keep the driver's existing torque limit and FFB gain.
    # https://simracingcockpit.gg/ac-evo-wheel-settings/
    street = preset {
      degrees = 1080;
      speed = 100;
      damper = 10;
      friction = 10;
    };
    # MOZA's AC recommendations for R3/R5, used here for circuit driving.
    # https://mozaracing.com/blogs/blog/moza-settings-guide-for-assetto-corsa
    gt = preset {
      degrees = 900;
      speed = 120;
      damper = 60;
      friction = 20;
      inertia = 150;
      damping = 20;
    };
    # Keep the AC range and reduce mechanical resistance for countersteering.
    # https://www.reddit.com/r/moza/comments/1nhrn4n/
    drift = preset {
      degrees = 900;
      speed = 120;
      damper = 10;
      friction = 10;
    };
    # SimRev R5 rally baseline. Boxflat's natural inertia slider starts at 100.
    # https://simrev.com/wheel-settings/moza-r5
    rally = preset {
      degrees = 540;
      speed = 100;
      damper = 6;
      friction = 6;
      damping = 8;
      trigger = 55;
    };
  };
  manifest = pkgs.writeText "r5-profiles.json" (builtins.toJSON profiles);
  python = pkgs.python3.withPackages (p: [
    p.evdev
    p.pyserial
    p.pyyaml
  ]);
  boxflat = pkgs.boxflat;
in
{
  pino.subcommands.wheel = {
    description = "Manage MOZA R5 profiles for the stock ES wheel";
    helpText = "Park the car and quit Boxflat before switching. Match the game's steering lock to the selected rotation.";
    commands =
      lib.mapAttrs (name: profile: {
        description = "Apply the ${name} R5 profile (${toString (profile.base.limit * 2)} degrees)";
      }) profiles
      // {
        list.description = "List R5 presets without connecting to the wheel";
        status.description = "Read the R5 settings and identify the matching preset";
      };
    script = ''
      export PYTHONPATH=${boxflat}/${pkgs.python3.sitePackages}
      exec ${python}/bin/python3 -s ${./scripts/wheel.py} ${manifest} \
        ${boxflat}/usr/share/boxflat/data/serial.yml ${pkgs.psmisc}/bin/fuser "$@"
    '';
  };

  home-manager.users.${config.pino.user.name} = { lib, ... }: {
    # Boxflat rewrites metadata even on other presets when selecting a default.
    # Keep writable copies and update only those unchanged since the last generation.
    home.file = lib.mapAttrs' (
      name: profile:
      lib.nameValuePair ".local/share/pino/wheel/${name}.yml" {
        text = builtins.toJSON profile;
      }
    ) profiles;
    home.activation.r5Presets = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      dir="$HOME/.config/boxflat/presets"
      for name in ${lib.concatStringsSep " " (builtins.attrNames profiles)}; do
        src=".local/share/pino/wheel/$name.yml"
        dest="$dir/Pino R5 $name.yml"
        if [[ ! -e "$dest" && ! -L "$dest" ]] || {
          [[ -n "''${oldGenPath:-}" && ! -L "$dest" ]] &&
            ${pkgs.diffutils}/bin/cmp -s "$oldGenPath/home-files/$src" "$dest"
        }; then
          run ${pkgs.coreutils}/bin/install -Dm600 "$HOME/$src" "$dest"
        fi
      done
    '';
  };
}
