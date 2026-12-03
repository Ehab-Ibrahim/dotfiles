# Tinyauth at https://auth.hooba.be: Pocket ID login for apps without OIDC.
# State: /var/lib/tinyauth (sessions); disposable. Each app sets its rules
# (services.tinyauth.settings.APPS_<NAME>_*), adds its Pocket ID group to
# services.pocket-id.provision.tinyauth and uses Caddy's forward_auth; see
# ./navidrome/pocketid.nix.
{config, ...}: let
  domain = "auth.hooba.be";
  url = "https://${domain}";
  port = 3001; # AdGuard has tinyauth's default, 3000
  issuer = config.services.pocket-id.settings.APP_URL;
  # In the state dir of pocket-id-tinyauth-provision (./pocket-id/provision.nix).
  secretFile = "/var/lib/pocket-id-tinyauth/client-secret";
in {
  # Apps add their groups here; Pocket ID only lets those sign in.
  services.pocket-id.provision.tinyauth.clients.tinyauth = {
    name = "Tinyauth";
    callbacks = ["${url}/api/oauth/callback/pocketid"];
    inherit secretFile;
  };

  services.tinyauth = {
    enable = true;
    settings = {
      APPURL = url;
      # Loopback only: tailscale0 is a trusted interface.
      SERVER_ADDRESS = "127.0.0.1";
      SERVER_PORT = port;
      AUTH_SECURECOOKIE = true;
      # Skip tinyauth's login page; go straight to Pocket ID.
      OAUTH_AUTOREDIRECT = "pocketid";
      OAUTH_PROVIDERS_POCKETID_CLIENTID = "tinyauth";
      OAUTH_PROVIDERS_POCKETID_AUTHURL = "${issuer}/authorize";
      OAUTH_PROVIDERS_POCKETID_TOKENURL = "${issuer}/api/oidc/token";
      OAUTH_PROVIDERS_POCKETID_USERINFOURL = "${issuer}/api/oidc/userinfo";
      OAUTH_PROVIDERS_POCKETID_REDIRECTURL = "${url}/api/oauth/callback/pocketid";
      # groups: for the per-app APPS_<NAME>_OAUTH_GROUPS checks.
      OAUTH_PROVIDERS_POCKETID_SCOPES = "openid,profile,email,groups";
    };
  };

  systemd.services.tinyauth = {
    after = ["pocket-id-tinyauth-provision.service"];
    wants = ["pocket-id-tinyauth-provision.service"];
    # systemd copies the root-only file for tinyauth.
    serviceConfig.LoadCredential = "CLIENT_SECRET:${secretFile}";
    environment.TINYAUTH_OAUTH_PROVIDERS_POCKETID_CLIENTSECRETFILE = "%d/CLIENT_SECRET";
  };

  services.caddy.virtualHosts.${domain} = {
    useACMEHost = "hooba.be";
    extraConfig = "reverse_proxy 127.0.0.1:${toString port}";
  };

  # Resolve locally; don't depend on AdGuard.
  networking.hosts."127.0.0.1" = [domain];
}
