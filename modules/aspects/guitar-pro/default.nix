# Guitar Pro uses its own Wine prefix and saved installer directory.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.pino.guitarPro;
  user = config.pino.user;
  installersDir = "${cfg.localDir}/installs";
  programDir = "${cfg.localDir}/program";
  soundbanksDir = "${cfg.localDir}/soundbanks";
  wine = pkgs.wineWow64Packages.stable;
  configureAudio = pkgs.writeShellScript "guitar-pro-audio" ''
    export WINEPREFIX=${lib.escapeShellArg cfg.winePrefix}
    mkdir -p "$WINEPREFIX" || exit 1
    exec ${wine}/bin/wine reg add 'HKCU\Software\Wine\Drivers' \
      /v Audio /t REG_SZ /d alsa /f
  '';
  guitarPro = pkgs.writeShellScriptBin "guitar-pro" ''
    export WINEPREFIX=${lib.escapeShellArg cfg.winePrefix}
    program=${lib.escapeShellArg "${programDir}/GuitarPro.exe"}
    if [ ! -f "$program" ]; then
      echo "Guitar Pro is not installed in $WINEPREFIX; run: pino os populate" >&2
      exit 1
    fi
    ${configureAudio} >/dev/null || exit 1
    exec ${wine}/bin/wine "$program" "$@"
  '';
  installGuitarPro = pkgs.writeShellScript "install-guitar-pro" ''
    set -euo pipefail
    export WINEPREFIX=${lib.escapeShellArg cfg.winePrefix}
    INSTALLERS=${lib.escapeShellArg installersDir}
    PROGRAM=${lib.escapeShellArg programDir}
    SOUNDBANKS=${lib.escapeShellArg soundbanksDir}
    BANK_LINK="$WINEPREFIX/drive_c/ProgramData/Arobas Music/Soundbanks"

    replace_exe() {
      ${
        if cfg.replacementExe == null then
          ":"
        else
          ''
            cp -- ${lib.escapeShellArg cfg.replacementExe} "$PROGRAM/GuitarPro.exe" || return 1
            echo ${lib.escapeShellArg "GuitarPro.exe replaced from ${cfg.replacementExe}"}
          ''
      }
    }

    link_soundbanks() {
      mkdir -p "$(dirname "$BANK_LINK")" || return 1
      if [ -L "$BANK_LINK" ] && [ "$(readlink "$BANK_LINK")" = "$SOUNDBANKS" ]; then
        return 0
      fi
      [ ! -e "$BANK_LINK" ] && [ ! -L "$BANK_LINK" ] || {
        echo "Soundbank destination already exists: $BANK_LINK" >&2
        return 1
      }
      ln -s "$SOUNDBANKS" "$BANK_LINK"
    }

    install_deps() {
      local installer="$1" work runtime
      ${configureAudio} >/dev/null || return 1
      [ -f "$WINEPREFIX/.guitar-pro-vcrun-ready" ] && return 0
      mkdir -p "$WINEPREFIX" || return 1
      ${wine}/bin/wineboot --init || return 1
      work=$(mktemp -d -p ${lib.escapeShellArg cfg.localDir} .guitar-pro-deps.XXXXXX) || return 1
      ${pkgs.innoextract}/bin/innoextract --extract --silent \
        --include 'tmp/120/vcredist_x64.exe' --include 'tmp/142/vcredist_x64.exe' \
        --output-dir "$work" "$installer" || { rm -rf "$work"; return 1; }
      for runtime in 120 142; do
        ${pkgs.coreutils}/bin/timeout 120 ${wine}/bin/wine \
          "$work/tmp/$runtime/vcredist_x64.exe" /quiet /norestart || { rm -rf "$work"; return 1; }
        ${pkgs.coreutils}/bin/timeout 30 ${wine}/bin/wineserver -w || { rm -rf "$work"; return 1; }
      done
      rm -rf "$work"
      touch "$WINEPREFIX/.guitar-pro-vcrun-ready"
    }

    ${lib.optionalString (cfg.replacementExe != null) ''
      [ -f ${lib.escapeShellArg cfg.replacementExe} ] || {
        echo "Replacement executable not found: "${lib.escapeShellArg cfg.replacementExe} >&2
        exit 1
      }
    ''}
    shopt -s nullglob
    installers=("$INSTALLERS"/*.exe)
    [ "''${#installers[@]}" -eq 1 ] || {
      echo "Expected one complete .exe in $INSTALLERS." >&2; exit 1
    }
    installer="''${installers[0]}"
    [ -f "$installer" ] && [[ "$installer" == *.exe ]] || {
      echo "Installer not found: $installer" >&2
      exit 1
    }
    if [ -f "$PROGRAM/GuitarPro.exe" ] && [ -d "$SOUNDBANKS/com.arobas-music.soundbank.standard" ]; then
      link_soundbanks || exit 1
      replace_exe || exit 1
      install_deps "$installer" || exit 1
      echo "Guitar Pro files already installed"
      exit 0
    fi
    [ ! -e "$PROGRAM" ] && [ ! -e "$SOUNDBANKS" ] || {
      echo "Partial Guitar Pro installation in ${cfg.localDir}; inspect it before retrying" >&2
      exit 1
    }
    mkdir -p ${lib.escapeShellArg cfg.localDir} || exit 1
    work=$(mktemp -d -p ${lib.escapeShellArg cfg.localDir} .guitar-pro-install.XXXXXX) || exit 1
    trap 'rm -rf "$work"' EXIT
    ${pkgs.innoextract}/bin/innoextract --extract --silent --output-dir "$work/main" "$installer" || exit 1
    [ -f "$work/main/app/GuitarPro.exe" ] && [ -f "$work/main/tmp/soundbank-full.exe" ] || {
      echo "Guitar Pro installer contents changed" >&2
      exit 1
    }
    ${pkgs.innoextract}/bin/innoextract --extract --silent --output-dir "$work/bank" \
      "$work/main/tmp/soundbank-full.exe" || exit 1
    bank_source="$work/bank/commonappdata/Arobas Music/Soundbanks"
    [ -d "$bank_source/com.arobas-music.soundbank.standard" ] || {
      echo "Guitar Pro soundbank contents changed" >&2
      exit 1
    }
    mv "$work/main/app" "$PROGRAM" || exit 1
    mv "$bank_source" "$SOUNDBANKS" || exit 1
    link_soundbanks || exit 1
    replace_exe || exit 1
    install_deps "$installer" || exit 1
    echo "Guitar Pro files installed in $PROGRAM and $SOUNDBANKS"
  '';
in
{
  imports = [ ./options.nix ];

  pino.artifacts.guitar-pro.target = installersDir;
  pino.populate.steps.guitar-pro = {
    command = [ (toString installGuitarPro) ];
    requiresSession = true;
    requiredMount = config.pino.artifacts.guitar-pro.requiredMount;
    prerequisite = ''
      shopt -s nullglob
      installers=(${lib.escapeShellArg installersDir}/*.exe)
      if [ "''${#installers[@]}" -ne 1 ]; then
        printf '%s\n' ${lib.escapeShellArg "Keep exactly one complete Guitar Pro installer .exe in ${installersDir}, then repeat populate."}
        exit 2
      fi
      ${lib.optionalString (cfg.replacementExe != null) ''
        if [ ! -f ${lib.escapeShellArg cfg.replacementExe} ]; then
          printf '%s\n' ${lib.escapeShellArg "Restore the declared replacement executable: ${cfg.replacementExe}"}
          exit 2
        fi
      ''}
    '';
  };
  assertions = [
    {
      assertion =
        (!(config.pino ? musicFull) || cfg.winePrefix != config.pino.musicFull.winePrefix)
        && cfg.winePrefix != "${user.home}/.wine";
      message = "Guitar Pro requires its own Wine prefix, separate from music-full and ~/.wine.";
    }
  ];

  environment.systemPackages = [
    wine
    guitarPro
  ];

  systemd.tmpfiles.rules = [
    "d ${cfg.localDir} 0755 ${user.name} users -"
    "d ${installersDir} 0755 ${user.name} users -"
  ];

  home-manager.users.${user.name}.xdg.desktopEntries.guitar-pro = {
    name = "Guitar Pro 8";
    exec = "${guitarPro}/bin/guitar-pro %F";
    icon = "guitar-pro";
    categories = [
      "Audio"
      "AudioVideo"
    ];
    mimeType = [ "application/x-guitar-pro" ];
  };

}
