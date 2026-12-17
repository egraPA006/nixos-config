{ osConfig, lib, pkgs, ... }:

let
  hostname = osConfig.networking.hostName;
  pinoConfigDir = osConfig.pino.configDir;
  createPdf = pkgs.callPackage ../../../pkgs/create-pdf { };
in
{
  # Nautilus passes selected local paths as separate arguments.
  xdg.dataFile."nautilus/scripts/Create PDF".source = pkgs.writeShellScript "create-pdf-nautilus" ''
    exec ${createPdf}/bin/create-pdf "$@"
  '';

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "x-scheme-handler/http"   = "chromium-browser.desktop";
      "x-scheme-handler/https"  = "chromium-browser.desktop";
      "text/html"               = "chromium-browser.desktop";
    };
  };

  dconf.settings = {
    "org/gnome/desktop/media-handling" = {
      automount = false;
      automount-open = false;
    };

    "org/gnome/desktop/session" = {
      idle-delay = lib.hm.gvariant.mkUint32 (if hostname == "la1n" then 600 else 0);
    };

    "org/gnome/desktop/screensaver" = {
      lock-enabled = hostname == "la1n";
    };

    "org/gnome/settings-daemon/plugins/power" = {
      idle-dim = false;
      sleep-inactive-ac-type = "nothing";
      sleep-inactive-battery-type = if hostname == "la1n" then "suspend" else "nothing";
    };

    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      gtk-theme = "Adwaita-dark";
      accent-color = "pink";
    };

    "org/gnome/desktop/background" = {
      picture-uri = "file://${pinoConfigDir}/hosts/${hostname}/wallpaper.jpg";
      picture-uri-dark = "file://${pinoConfigDir}/hosts/${hostname}/wallpaper.jpg";
      picture-options = "zoom";
    };

    "org/gnome/shell" = {
      favorite-apps = [
        "org.gnome.Console.desktop"
        "chromium-browser.desktop"
        "org.gnome.Nautilus.desktop"
        "org.telegram.desktop.desktop"
      ];
      enabled-extensions = [
        "appindicatorsupport@rgcjonas.gmail.com"
        "clipboard-history@alexsaveau.dev"
        "tiling-assistant@leleat-on-github"
      ];
    };
  };
}
