# horus

Headless home server: Lenovo Y50-70 laptop, lid closed, wired Ethernet.

## Layout

- `configuration.nix`: host setup (power, SSH, users, Nix); imports `services/`.
- `services/`: one module per service, or a folder whose `default.nix` imports
  its extras (e.g. Pocket ID login).
- `disko.nix`: disk layout. ~72G of LVM is left free, e.g.
  `sudo lvextend -r -L +20G /dev/pool/srv`.
- `backup.nix`: restic backups.
- `secrets.yaml`: sops-encrypted secrets.
- `hardware-configuration.nix`: generated at install.

horus, Home Manager included (`useGlobalPkgs`), builds from `nixpkgs-stable`
(`nixos-26.11`); other hosts use `nixos-unstable`.

## Services

Each module owns everything for its service, so dropping its import removes it:

- a Caddy vhost `<name>.hooba.be` (`useACMEHost = "hooba.be"`) and a
  `networking.hosts` entry, so horus resolves it without AdGuard;
- its secrets (`sops.secrets.<name>`);
- optionally a `backup.nix`;
- a header comment: URL, state paths, after-reinstall steps. Without a
  `backup.nix`, back up the state before reinstalling.

Large data goes on `/srv`, a separate volume.

## Secrets

sops-nix decrypts `secrets.yaml` at activation into root-only files
(`config.sops.secrets.<name>.path`). Recipients (`/.sops.yaml`): the PC, and a
login-less horus key stored in rbw as `ssh-sops-horus` and staged at install.
On the PC, sops reads keys from rbw (`home-manager/services/rbw.nix`).

- edit: `sops hosts/horus/secrets.yaml`
- after changing recipients: `sops updatekeys -y hosts/horus/secrets.yaml`

## Backups

One restic repository and nightly job. To enable, add `restic_environment`
(`RESTIC_PASSWORD`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`) to
`secrets.yaml` and set `backup.repository`.

A service opts in with `backup.services.<name>` in its `backup.nix`:

- `paths`: directories to snapshot; a restore replaces them whole. For
  `DynamicUser` services, use `/var/lib/private/<name>`.
- `prepare`: copies live state into `paths` without stopping the service
  (`pg_dump`, `sqlite3 <db> ".backup <copy>"`).
- `units`, `restore`: units stopped while restoring, and shell that loads the
  copies.

Restore: `sudo restore-<name> [snapshot-id]` (default: latest), or
`sudo restore-horus [snapshot-id]` for every service.

## TLS

Caddy holds one wildcard `*.hooba.be` Let's Encrypt cert via DNS-01, using an
Infomaniak API token (`dns:read`, `dns:write`) from sops; without it, a
self-signed placeholder. Nothing is exposed to the internet; LAN clients resolve
`*.hooba.be` through AdGuard rewrites.

## Install (wipes the SSD)

Boot a NixOS minimal ISO from USB (nixos-anywhere's kexec installer hangs the
NIC).

1. Boot the USB, run `sudo passwd root`, note the IP.
2. Stage the sops key (`--extra-files` copies it into the new system):
   ```
   umask 077
   mkdir -p ~/horus-extra/var/lib/sops-nix
   rbw get ssh-sops-horus -f private_key > ~/horus-extra/var/lib/sops-nix/sops_ed25519_key
   ```
3. From this repo on the PC:
   ```
   ssh-copy-id -f -o PubkeyAuthentication=no root@<ip>
   nix run github:nix-community/nixos-anywhere -- \
     --flake .#horus --phases disko,install --target-host root@<ip> \
     --extra-files ~/horus-extra
   ```
4. Remove the USB and reboot. Then `ssh-keygen -R 192.168.0.4`, `ssh horus`,
   and replace the initial password (`changeme`) with `passwd`.
5. Run `sudo restore-horus`, then the after-reinstall steps in each service
   module's header.

## Deploy

From the PC: `nixos-deploy horus` (`nixos-rebuild switch` over SSH, keeping the
build as a GC root; extra arguments pass through).

## Troubleshooting

NIC hangs (link up, no traffic): at the keyboard, run
`sudo modprobe -r r8169 && sudo modprobe r8169`. Avoid `sudo lspci -vv`:
reading the NIC's VPD likely caused a hang.
