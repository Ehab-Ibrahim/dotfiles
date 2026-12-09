# Snapshots the Nextcloud home and a database dump, which survives PostgreSQL
# major upgrades. Files may be newer than the dump; the restore re-scans them.
{
  config,
  lib,
  pkgs,
  ...
}: let
  dumpDir = "/var/backup/nextcloud";
  dump = "${dumpDir}/nextcloud.dump";
  db = config.services.nextcloud.config.dbname;

  # Peer auth.
  asPostgres = tool: "${pkgs.util-linux}/bin/runuser -u postgres -- ${lib.getExe' config.services.postgresql.package tool}";
  # Switches user itself.
  occ = "${config.services.nextcloud.occ}/bin/nextcloud-occ";
in {
  backup.services.nextcloud = {
    paths = [config.services.nextcloud.home dumpDir];

    # A failed dump keeps the last good one.
    prepare = ''
      install -d -m 0700 ${dumpDir}
      ${asPostgres "pg_dump"} --format=custom ${db} > ${dump}.tmp
      mv ${dump}.tmp ${dump}
    '';

    units = ["phpfpm-nextcloud.service" "nextcloud-cron.timer" "nextcloud-cron.service"];

    # Replaces the schema a fresh deploy created.
    restore = ''
      systemctl start postgresql.service
      ${asPostgres "dropdb"} --if-exists ${db}
      ${asPostgres "createdb"} --owner=nextcloud ${db}
      ${asPostgres "pg_restore"} --no-owner --role=nextcloud --dbname=${db} ${dump}
      ${lib.optionalString config.services.nextcloud.configureRedis ''
        # Stale locks and cache.
        systemctl restart redis-nextcloud.service
      ''}
      systemctl start nextcloud-setup.service
      # Pick up files newer than the dump; make clients resync.
      ${occ} files:scan --all
      ${occ} maintenance:data-fingerprint
    '';
  };
}
