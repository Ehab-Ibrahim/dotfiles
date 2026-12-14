# Work identity for repos under ~/projects/magics
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.work;
  workEmail = "ehab.ibrahim@magics.tech";
  workSigningKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBMHILbfocmWarx/uPhREd9UX/IfufvHz4gO7RDyQU3n";

  # ssh-keygen ignores IdentityAgent
  ssh-keygen-work = pkgs.writeShellScript "ssh-keygen-work" ''
    SSH_AUTH_SOCK="${cfg.sshAgentSocket}" exec ${pkgs.openssh}/bin/ssh-keygen "$@"
  '';
in {
  options.work.sshAgentSocket = lib.mkOption {
    type = lib.types.str;
    example = "$HOME/.bitwarden-ssh-agent.sock";
    description = "SSH agent socket holding the work key; shell variables are expanded.";
  };

  config = {
    programs.git.includes = [
      {
        condition = "gitdir:~/projects/magics/";
        contents = {
          user.email = workEmail;
          user.signingKey = "key::${workSigningKey}";
          core.sshCommand = "ssh -o IdentityAgent=${cfg.sshAgentSocket}";
          gpg.ssh.program = "${ssh-keygen-work}";
        };
      }
    ];

    xdg.configFile."git/allowed_signers".text = ''
      ${workEmail} ${workSigningKey}
    '';
  };
}
