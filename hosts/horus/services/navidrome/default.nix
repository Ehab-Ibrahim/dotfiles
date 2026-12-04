# Navidrome at https://music.hooba.be. State: /var/lib/navidrome, /srv/music.
# After a reinstall restore both. On a fresh install, the first user to sign in
# via Pocket ID becomes admin. Subsonic apps need a password: each user sets
# one on their Navidrome profile page.
{...}: let
  domain = "music.hooba.be";
  musicDir = "/srv/music";
in {
  imports = [
    # Pocket ID login; required: Navidrome trusts the header it sets.
    ./pocketid.nix
    # Optional uploads: /srv/music as /Music in Nextcloud.
    ./nextcloud.nix
  ];

  services.navidrome = {
    enable = true;
    settings = {
      MusicFolder = musicDir;
      # Users come from the Remote-User header set by Caddy; unknown users are
      # created on first visit, the first one as admin.
      ExtAuth.TrustedSources = "127.0.0.1/32";
      # Jellyfin apps at /jellyfin sign in via Quick Connect: no password needed.
      Jellyfin.Enabled = true;
    };
  };
  # /srv must be mounted first.
  systemd.services.navidrome.unitConfig.RequiresMountsFor = [musicDir];

  # Resolve locally; don't depend on AdGuard.
  networking.hosts."127.0.0.1" = [domain];
}
