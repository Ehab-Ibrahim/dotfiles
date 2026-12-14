{config, ...}: let
  name = "Ehab Ibrahim";
  email = "e.m.ibrahim@outlook.com";
  signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICue7k+YhwVJinX1QZQH6gtUfX2VJ98Ho/ptS6YMrtG";
in {
  programs.git = {
    enable = true;
    settings = {
      user.name = name;
      user.email = email;
      merge.conflictstyle = "zdiff3";
      pull.ff = true;
      pull.rebase = true;
      # Configure signing commits with SSH
      gpg.format = "ssh";
      gpg.ssh.allowedSignersFile = "${config.xdg.configHome}/git/allowed_signers";
      user.signingKey = "key::${signingKey}";
      commit.gpgsign = true;
    };
  };

  xdg.configFile."git/allowed_signers".text = ''
    ${email} ${signingKey}
  '';
}
