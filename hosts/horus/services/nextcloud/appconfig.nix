# services.nextcloud.appConfig and externalMounts: declarative Nextcloud state
# (DB-backed). nextcloud-appconfig runs on boot and when the spec changes.
# state.json holds the last spec applied in full: apps dropped from extraApps
# are disabled, dropped keys and mounts deleted, so removing a module leaves
# nothing behind. A failed run doesn't update state.json, so it retries next
# time. nextcloud-setup enables apps.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.nextcloud;
  occ = "${cfg.occ}/bin/nextcloud-occ";
  # Kept next to the DB-backed state it describes.
  state = "${cfg.home}/nixos-appconfig.json";
  spec = pkgs.writeText "nextcloud-appconfig.json" (builtins.toJSON {
    # files_external is built in; listed so the last mount's removal disables it.
    apps = lib.attrNames cfg.extraApps ++ lib.optional (cfg.externalMounts != {}) "files_external";
    config = cfg.appConfig;
    mounts = cfg.externalMounts;
  });

  reconcile = pkgs.writers.writeNu "nextcloud-appconfig" ''
    let wanted = open ${spec}
    let state = "${state}"
    # Defaults fill keys a state.json from an older spec lacks.
    let old = {apps: [], config: {}, mounts: {}} | merge (if ($state | path exists) { open $state } else { {} })

    # Mounts first: their occ commands go away once files_external is disabled.
    if ($wanted.mounts | is-not-empty) or ($old.mounts | is-not-empty) {
      ^${occ} app:enable files_external
      let current = ^${occ} files_external:list --output=json | from json
      # Dropped or changed since the last run: delete, then recreate below.
      let stale = $old.mounts | columns | where {|k| ($wanted.mounts | get -o $k) != ($old.mounts | get $k) }
      for m in ($current | where mount_point in $stale) { ^${occ} files_external:delete $m.mount_id --yes }
      let have = $current | where mount_point not-in $stale | get mount_point
      for k in ($wanted.mounts | columns | where $it not-in $have) {
        ^${occ} files_external:create $k local null::null -c $"datadir=($wanted.mounts | get $k)"
      }
    }

    for app in ($old.apps | where $it not-in $wanted.apps) { ^${occ} app:disable $app }
    for app in ($old.config | columns) {
      let keep = $wanted.config | get -o $app | default {} | columns
      for key in ($old.config | get $app | columns | where $it not-in $keep) {
        ^${occ} config:app:delete $app $key
      }
    }
    for app in ($wanted.config | columns) {
      for kv in ($wanted.config | get $app | transpose key value) {
        ^${occ} config:app:set $app $kv.key $"--value=($kv.value)"
      }
    }

    $wanted | to json | save --force $"($state).tmp"
    mv --force $"($state).tmp" $state
  '';
in {
  options.services.nextcloud = {
    appConfig = lib.mkOption {
      type = with lib.types; attrsOf (attrsOf str);
      default = {};
      example = {richdocuments.wopi_url = "https://office.example.com";};
      description = "App config keys per app, set with occ config:app:set.";
    };
    externalMounts = lib.mkOption {
      type = with lib.types; attrsOf str;
      default = {};
      example = {"/Music" = "/srv/music";};
      description = "files_external admin mounts: mount point -> local path.";
    };
  };

  config.systemd.services.nextcloud-appconfig = {
    description = "Reconcile Nextcloud app config";
    wantedBy = ["multi-user.target"];
    after = ["nextcloud-setup.service"] ++ lib.optional cfg.configureRedis "redis-nextcloud.service";
    before = ["phpfpm-nextcloud.service"];
    unitConfig.RequiresMountsFor = cfg.home;
    serviceConfig = {
      Type = "oneshot";
      # Active after success, so a changed spec restarts it on switch.
      RemainAfterExit = true;
      User = "nextcloud";
      ExecStart = reconcile;
    };
  };
}
