# Nextcloud at https://cloud.hooba.be.
# State: /srv/nextcloud, /srv/postgresql; backed up by ./backup.nix.
{pkgs, ...}: let
  domain = "cloud.hooba.be";
  port = 8081;
  stateDir = "/srv/nextcloud";
in {
  imports = [
    ./backup.nix
    # Keep: cleans up after the optional modules below.
    ./appconfig.nix
    ./collabora.nix
    # Optional Pocket ID login; drop this import to use local accounts only.
    ./pocketid.nix
  ];

  # Resolve locally; don't depend on AdGuard.
  networking.hosts."127.0.0.1" = [domain];

  services.nextcloud = {
    enable = true;
    package = pkgs.nextcloud35;
    hostName = domain;
    home = stateDir;

    # Caddy terminates TLS.
    https = false;

    config.dbtype = "pgsql";
    database.createLocally = true;
    configureRedis = true;
    caching.apcu = true;
    appstoreEnable = false;

    settings = {
      # Land on Files after login instead of the dashboard.
      defaultapp = "files";
      # Host used for web-request URLs; overrides any stale value in config.php.
      overwritehost = domain;
      # Links built during web requests; Caddy talks plain HTTP to nginx.
      overwriteprotocol = "https";
      # Links built outside web requests (cron jobs, occ).
      "overwrite.cli.url" = "https://${domain}";
      # Read the real client IP from Caddy's X-Forwarded-For.
      trusted_proxies = ["127.0.0.1"];
      # Collabora and Pocket ID resolve to loopback.
      allow_local_remote_servers = true;
    };
  };

  # /srv must be mounted first.
  systemd.services.nextcloud-setup.unitConfig.RequiresMountsFor = stateDir;

  # Custom dataDir isn't provisioned by the postgres module.
  services.postgresql.dataDir = "/srv/postgresql";
  systemd.tmpfiles.rules = ["d /srv/postgresql 0700 postgres postgres - -"];

  # Loopback port; Caddy owns 80/443.
  services.nginx.virtualHosts.${domain} = {
    listen = [
      {
        addr = "127.0.0.1";
        port = port;
      }
    ];
  };

  services.caddy.virtualHosts.${domain} = {
    useACMEHost = "hooba.be";
    extraConfig = "reverse_proxy 127.0.0.1:${toString port}";
  };

  # First boot: no admin password is stored in the Nix store. Create it with:
  #   sudo nextcloud-occ user:add admin
  #   sudo nextcloud-occ group:adduser admin admin
}
