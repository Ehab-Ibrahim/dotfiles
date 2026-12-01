# services.nextcloud.appConfig: declarative Nextcloud app config (DB-backed).
# nextcloud-appconfig runs on boot and when the spec changes. state.json holds
# the last spec applied in full: apps dropped from extraApps are disabled and
# dropped keys deleted, so removing a module leaves nothing behind. A failed
# run doesn't update state.json, so it retries next time. nextcloud-setup
# enables apps.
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
    apps = lib.attrNames cfg.extraApps;
    config = cfg.appConfig;
  });

  reconcile = pkgs.writers.writeNu "nextcloud-appconfig" ''
    let wanted = open ${spec}
    let state = "${state}"
    let old = if ($state | path exists) { open $state } else { {apps: [], config: {}} }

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
  options.services.nextcloud.appConfig = lib.mkOption {
    type = with lib.types; attrsOf (attrsOf str);
    default = {};
    example = {richdocuments.wopi_url = "https://office.example.com";};
    description = "App config keys per app, set with occ config:app:set.";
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
