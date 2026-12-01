# Collabora Online at https://office.hooba.be for Nextcloud Office.
# State: /var/lib/cool; disposable. Dropping this import removes everything;
# appconfig.nix then disables richdocuments and deletes its keys.
{config, ...}: let
  domain = "office.hooba.be";
  cloud = "https://${config.services.nextcloud.hostName}";
  url = "https://${domain}";
in {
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
    # Owned here so a stale auto-detected value is deleted on removal.
    public_wopi_url = url;
    wopi_allowlist = "127.0.0.1/32";
  };

  services.caddy.virtualHosts.${domain} = {
    useACMEHost = "hooba.be";
    extraConfig = "reverse_proxy 127.0.0.1:${toString config.services.collabora-online.port}";
  };

  # Resolve locally; don't depend on AdGuard.
  networking.hosts."127.0.0.1" = [domain];
}
