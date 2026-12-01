# Collabora Online at https://office.hooba.be for Nextcloud Office.
# State: /var/lib/cool; disposable. Dropping this import removes everything;
# appconfig.nix then disables richdocuments and deletes its keys.
{
  config,
  lib,
  pkgs,
  ...
}: let
  domain = "office.hooba.be";
  cloud = "https://${config.services.nextcloud.hostName}";
  url = "https://${domain}";
  occ = "${config.services.nextcloud.occ}/bin/nextcloud-occ";
in {
  # Arabic fonts: corefonts' Arial/Times have Arabic; Arabic in Calibri falls
  # back to Naskh UI (as on Android), not taller DejaVu. Jails inherit env.
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "corefonts";
  systemd.services.coolwsd.environment.FONTCONFIG_FILE = pkgs.writeText "fonts.conf" ''
    <fontconfig>
      <include>${pkgs.makeFontsConf {fontDirectories = [pkgs.corefonts pkgs.noto-fonts];}}</include>
      <match>
        <test name="lang" compare="contains"><string>ar</string></test>
        <edit name="family" mode="append" binding="strong"><string>Noto Naskh Arabic UI</string></edit>
      </match>
    </fontconfig>
  '';

  services.collabora-online = {
    enable = true;

    # Only Nextcloud may open documents.
    aliasGroups = [{host = cloud;}];

    settings = {
      # coolwsd 25.04 sets this mode under the wrong key for aliasGroups.
      storage.wopi.alias_groups."@mode" = "groups";

      # Caddy terminates TLS.
      ssl = {
        enable = false;
        termination = true;
      };

      # proto "all" binds only [::1]; Caddy proxies to 127.0.0.1.
      net = {
        listen = "loopback";
        proto = "IPv4";
      };

      # Less idle memory.
      num_prespawn_children = 1;
      per_document.idle_timeout_secs = 1800;
    };
  };

  services.nextcloud.extraApps = {
    inherit (config.services.nextcloud.package.packages.apps) richdocuments;
  };

  services.nextcloud.appConfig.richdocuments = {
    wopi_url = url;
    # Written by activate-config; declared so removal deletes them.
    public_wopi_url = url;
    wopi_callback_url = "";
    wopi_allowlist = "127.0.0.1/32";
  };

  # Fetch discovery (the editor URL) now instead of on the hourly job. Wait for
  # Collabora first: activate-config deletes the cached copy before fetching.
  systemd.services.nextcloud-collabora-activate = {
    description = "Fetch Collabora discovery for Nextcloud Office";
    wantedBy = ["multi-user.target"];
    after = ["nextcloud-appconfig.service" "coolwsd.service"];
    restartTriggers = [url config.services.collabora-online.package];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "nextcloud";
      ExecStartPre = "${lib.getExe pkgs.curl} -fsS -o /dev/null --retry 30 --retry-delay 2 --retry-all-errors ${url}/hosting/discovery";
      ExecStart = "${occ} richdocuments:activate-config";
    };
  };

  services.caddy.virtualHosts.${domain} = {
    useACMEHost = "hooba.be";
    extraConfig = "reverse_proxy 127.0.0.1:${toString config.services.collabora-online.port}";
  };

  # Resolve locally; don't depend on AdGuard.
  networking.hosts."127.0.0.1" = [domain];
}
