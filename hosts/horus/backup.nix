# One restic repository and nightly job for every service in `backup.services`.
# Set `repository` to enable; needs `restic_environment` in secrets.yaml
# (RESTIC_PASSWORD, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY).
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.backup;
  services = lib.attrValues cfg.services;
  paths = lib.concatLists (lib.catAttrs "paths" services);

  # Root check; resolves one snapshot for every path and service.
  preamble = name: ''
    if [ "$EUID" -ne 0 ]; then
      echo "restore-${name}: run with sudo" >&2
      exit 1
    fi
    snapshot=$(restic-horus snapshots --json "''${1:-latest}" | jq -er '.[0].id')
  '';

  restoreScript = name: service: let
    units = lib.escapeShellArgs service.units;
  in
    pkgs.writeShellApplication {
      name = "restore-${name}";
      runtimeInputs = [pkgs.jq pkgs.systemd];
      text = ''
        ${preamble name}
        ${lib.optionalString (service.units != []) "systemctl stop ${units}"}
        ${
          # UIDs differ between installs; tmpfiles re-links store paths.
          lib.concatMapStrings (dir: let
            path = lib.escapeShellArg dir;
          in ''
            restic-horus restore "$snapshot":${path} --target ${path} \
              --delete --ownership-by-name --verify
            systemd-tmpfiles --create --prefix=${path}
          '')
          service.paths
        }
        ${service.restore}
        ${lib.optionalString (service.units != []) "systemctl start ${units}"}
        echo "restored ${name} from $snapshot"
      '';
    };
  restoreScripts = lib.mapAttrs restoreScript cfg.services;

  restoreAll = pkgs.writeShellApplication {
    name = "restore-horus";
    runtimeInputs = [pkgs.jq];
    text = ''
      ${preamble "horus"}
      ${lib.concatMapStrings (script: "${lib.getExe script} \"$snapshot\"\n") (lib.attrValues restoreScripts)}
    '';
  };
in {
  options.backup = {
    repository = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "s3:https://s3.eu-central-003.backblazeb2.com/horus-restic";
      description = "restic repository URL; null disables backups.";
    };

    services = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          paths = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            description = "Directories to snapshot; a restore replaces them whole.";
          };
          prepare = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Shell run before the snapshot, e.g. a database dump; must not stop the service.";
          };
          units = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "Units stopped during a restore.";
          };
          restore = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Shell run after the files are restored, before `units` start.";
          };
        };
      });
      default = {};
      description = "What each service backs up.";
    };
  };

  config = lib.mkIf (cfg.repository != null) {
    sops.secrets.restic_environment = {};

    services.restic.backups.horus = {
      inherit (cfg) repository;
      inherit paths;
      environmentFile = config.sops.secrets.restic_environment.path;
      initialize = true;
      # Hooks run without errexit.
      backupPrepareCommand = "set -euo pipefail\n" + lib.concatLines (lib.catAttrs "prepare" services);

      pruneOpts = ["--keep-daily 7" "--keep-weekly 5" "--keep-monthly 12"];
      timerConfig = {
        OnCalendar = "03:30";
        RandomizedDelaySec = "30m";
        Persistent = true;
      };
    };

    # Skip unmounted filesystems.
    systemd.services.restic-backups-horus.unitConfig.RequiresMountsFor = paths;

    environment.systemPackages = lib.attrValues restoreScripts ++ [restoreAll];
  };
}
