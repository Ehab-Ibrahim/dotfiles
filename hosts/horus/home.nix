{pkgs, ...}: {
  imports = [
    ../../home-manager/settings/home-manager.nix
    ../../home-manager/shell/fish.nix
    ../../home-manager/tooling/common-cli.nix
    ../../home-manager/tooling/git.nix
    ../../home-manager/tooling/helix.nix
  ];

  # Ship dotfiles with each deploy instead of linking into a ~/dotfiles clone
  dotfiles.mutable = false;

  # Home Manager is shared at unstable, while horus' pkgs are 26.11; the
  # release-check warning is expected here (packages still come from 26.11).
  home = {
    enableNixpkgsReleaseCheck = false;
    stateVersion = "26.11";
  };
}
