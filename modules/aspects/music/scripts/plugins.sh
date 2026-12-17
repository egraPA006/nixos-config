prepare() {
  mkdir -p "$WINE_PREFIX" "$INSTALLERS" "$WIN_PLUGINS" "$STAMPS" || return 1
  if [ ! -f "$WINE_PREFIX/system.reg" ]; then
    echo "Initializing Wine prefix: $WINE_PREFIX"
    mkdir -p "$WINE_PREFIX"
    wineboot --init || return 1
  fi
  for plugin_dir in \
    "$WIN_PLUGINS" \
    "$WINE_PREFIX/drive_c/Program Files/Steinberg/VstPlugins" \
    "$WINE_PREFIX/drive_c/Program Files/VstPlugins" \
    "$WINE_PREFIX/drive_c/Program Files/Common Files/VST3" \
    "$WINE_PREFIX/drive_c/Program Files/Common Files/CLAP"; do
    mkdir -p "$plugin_dir" || return 1
    if ! yabridgectl list 2>/dev/null | grep -Fq "$plugin_dir"; then
      yabridgectl add "$plugin_dir" || return 1
    fi
  done
}

run_installer() {
  local installer="$1"
  case "${installer,,}" in
  *.exe) music-wine-offline "$installer" "${@:2}" ;;
  *.msi) music-wine-offline msiexec /i "$installer" "${@:2}" ;;
  *)
    echo "Unsupported installer: $installer (expected .exe or .msi)" >&2; return 1
    ;;
  esac
}

install_extracted() (
  local installer="$1" work source target
  shift
  [ "$#" -gt 0 ] || {
    echo "No extracted files declared" >&2; exit 1
  }
  work=$(mktemp -d) || exit 1
  trap 'rm -rf "$work"' EXIT
  bwrap --unshare-net --bind / / -- \
    innoextract --extract --exclude-temp --silent --output-dir "$work" "$installer" || exit 1
  while [ "$#" -ge 2 ]; do
    source="$work/$1"
    target="$WINE_PREFIX/$2"
    shift 2
    if [ -d "$source" ]; then
      mkdir -p "$target" || exit 1
      cp -a "$source/." "$target/" || exit 1
    elif [ -f "$source" ]; then
      install -Dm644 "$source" "$target" || exit 1
    else
      echo "Missing file in Inno Setup archive: $source" >&2
      exit 1
    fi
  done
  [ "$#" -eq 0 ]
)

install_links() {
  local directory="$1" source target
  shift
  [ "$#" -gt 0 ] || {
    echo "No links declared" >&2; return 1
  }
  while [ "$#" -ge 2 ]; do
    source="$directory/$1"
    target="$WINE_PREFIX/$2"
    shift 2
    [ -e "$source" ] || {
      echo "Missing saved content: $source" >&2; return 1
    }
    if [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
      continue
    fi
    if [ -e "$target" ] || [ -L "$target" ]; then
      echo "Destination already exists: $target" >&2
      return 1
    fi
    mkdir -p "$(dirname "$target")" || return 1
    ln -s "$source" "$target" || return 1
  done
  [ "$#" -eq 0 ]
}

install_dependencies() {
  [ "$#" -gt 0 ] || return 0
  local installed_verbs probe verb missing=0
  if ! probe=$(wine cmd.exe /c exit 2>&1); then
    if printf '%s\n' "$probe" | grep -q 'version mismatch'; then
      echo "Wine was updated while its old server was running." >&2
      echo "Close Wine applications and restart the session, then retry populate." >&2
    else
      printf '%s\n' "$probe" >&2
    fi
    return 1
  fi
  installed_verbs=$(winetricks list-installed 2>/dev/null) || installed_verbs=""
  for verb in "$@"; do
    if ! printf '%s\n' "$installed_verbs" | grep -Fxq "$verb"; then
      missing=1
      break
    fi
  done
  [ "$missing" -eq 0 ] && return 0
  for verb in "$@"; do winetricks -q "$verb" || return 1; done
  wineserver -k || return 1
  timeout 30 wineserver -w || return 1
}

install_declared() {
  local name="$1" filename="$2" expected="$3" signature="$4" method="$5" hook="$6"
  shift 6
  local installer="$INSTALLERS/$filename"
  if [ "$method" = link ]; then
    [ -d "$installer" ] || {
      echo "Missing saved content for $name: $installer" >&2; return 1
    }
    install_links "$installer" "$@" || return 1
    run_post_install "$hook" "$name" "$installer" || return 1
    echo "Linked: $name"
    return 0
  fi
  local stamp="$STAMPS/$(printf '%s' "$name" | sha256sum | cut -d' ' -f1)"
  [ -f "$installer" ] || {
    echo "Missing installer for $name: $installer" >&2; return 1
  }
  local actual
  actual=$(sha256sum "$installer") || return 1
  actual="${actual%% *}"
  if [ -n "$expected" ] && [ "$actual" != "$expected" ]; then
    echo "Checksum mismatch for $name: $installer" >&2
    return 1
  fi
  if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$signature $actual" ]; then
    echo "Already installed: $name"
    return 0
  fi
  echo "Installing: $name"
  case "$method" in
  wine) run_installer "$installer" "$@" || return 1 ;;
  innoextract) install_extracted "$installer" "$@" || return 1 ;;
  *)
    echo "Unsupported installation method: $method" >&2; return 1
    ;;
  esac
  run_post_install "$hook" "$name" "$(dirname "$installer")" || return 1
  printf '%s %s\n' "$signature" "$actual" >"$stamp"
}

run_post_install() {
  [ -n "$1" ] || return 0
  echo "Post-install: $2"
  PLUGIN_NAME="$2" INSTALLER_DIR="$3" "$1" || {
    echo "Post-install failed: $2" >&2
    return 1
  }
}
