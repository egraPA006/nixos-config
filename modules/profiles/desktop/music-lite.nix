# Guitar amp sim via NAM (Neural Amp Modeler).

# PipeWire and low-latency settings come from the shared music base.
{ config, pkgs, ... }:
let
  cfg        = config.pino.musicLite;
  ampsDir    = "${cfg.localDir}/amps";
  pluginUri  = "http://github.com/mikeoliphant/neural-amp-modeler-lv2";
  modelParam = "${pluginUri}#model";
in
{
  imports = [ ./music-lite-options.nix ./music-base.nix ];

  config = {
    assertions = [{
      assertion = !(config.pino ? musicFull);
      message = "Choose one music stack per host (music-lite or music-full).";
    }];
    environment.systemPackages = with pkgs; [
      neural-amp-modeler-lv2
      jalv
      lingot
    ];

    systemd.tmpfiles.rules = [
      "d ${cfg.localDir} 0755 ${config.pino.user.name} users -"
      "d ${ampsDir} 0755 ${config.pino.user.name} users -"
    ];

    pino.subcommands.music.commands.nam = {
      description = "Play through a saved NAM model until Ctrl+C";
      usage = "<model>";
      script = ''
        [ "$#" -eq 1 ] && [[ "$1" =~ ^[A-Za-z0-9._\ -]+$ ]] || {
          echo "Usage: pino music nam <model>" >&2; exit 1
        }
        model="${ampsDir}/$1.nam"
        [ -f "$model" ] || { echo "Missing model: $model" >&2; exit 1; }
        state=$(mktemp -d)
        trap 'rm -rf -- "$state"' EXIT
        cat > "$state/state.ttl" <<TTL
        @prefix atom: <http://lv2plug.in/ns/ext/atom#> .
        @prefix lv2: <http://lv2plug.in/ns/lv2core#> .
        @prefix pset: <http://lv2plug.in/ns/ext/presets#> .
        @prefix state: <http://lv2plug.in/ns/ext/state#> .
        <> a pset:Preset ; lv2:appliesTo <${pluginUri}> ;
          state:state [ <${modelParam}> $(jq -Rn --arg path "$model" '$path')^^atom:Path ] .
        TTL
        ${pkgs.jalv}/bin/jalv -l "$state" "${pluginUri}"
      '';
    };
  };
}
