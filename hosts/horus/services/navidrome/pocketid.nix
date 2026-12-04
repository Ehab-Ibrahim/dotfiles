# Pocket ID login for Navidrome via ../tinyauth.nix; only Music Users may sign
# in. /rest/* (Subsonic apps), /jellyfin (Jellyfin apps) and /share/* (public
# shares) skip the login.
{config, ...}: let
  domain = "music.hooba.be";
  tinyauth = "127.0.0.1:${toString config.services.tinyauth.settings.SERVER_PORT}";
  navidrome = "127.0.0.1:${toString config.services.navidrome.settings.Port}";
in {
  services.pocket-id.provision.tinyauth.groups.music_users = "Music Users";

  services.tinyauth.settings = {
    APPS_MUSIC_CONFIG_DOMAIN = domain;
    APPS_MUSIC_OAUTH_GROUPS = "music_users";
    APPS_MUSIC_PATH_ALLOW = "^/(rest/|share/|jellyfin(/|$))";
  };

  services.navidrome.settings.ExtAuth.LogoutURL = "${config.services.tinyauth.settings.APPURL}/logout";

  services.caddy.virtualHosts.${domain} = {
    useACMEHost = "hooba.be";
    extraConfig = ''
      # route: strip a client-sent Remote-User before forward_auth sets it
      # (skipped paths get none).
      route {
        request_header -Remote-User
        forward_auth ${tinyauth} {
          uri /api/auth/caddy
          copy_headers Remote-User
        }
        reverse_proxy ${navidrome}
      }
    '';
  };
}
