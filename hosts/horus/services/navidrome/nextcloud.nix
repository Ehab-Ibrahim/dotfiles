# Uploads for Navidrome: /srv/music appears as /Music in Nextcloud's Files.
# Dropping this import removes the mount (via ../nextcloud/appconfig.nix).
{
  config,
  lib,
  ...
}: let
  musicDir = config.services.navidrome.settings.MusicFolder;
in {
  services.nextcloud.externalMounts."/Music" = musicDir;

  # Nextcloud writes (umask 0022); setgid gives new files the navidrome group.
  systemd.tmpfiles.settings.navidromeDirs.${musicDir}.d = lib.mkForce {
    mode = "2750";
    user = "nextcloud";
    group = "navidrome";
  };
}
