# Expose the Windows SSH agent at $XDG_RUNTIME_DIR/wsl2-ssh-agent.sock
{pkgs, ...}: {
  systemd.user.services.wsl2-ssh-agent = {
    Unit = {
      Description = "Bridge the Windows SSH agent into WSL";
    };
    Service = {
      # Clear a stale socket
      ExecStartPre = "${pkgs.coreutils}/bin/rm -f %t/wsl2-ssh-agent.sock";
      ExecStart = "${pkgs.wsl2-ssh-agent}/bin/wsl2-ssh-agent -foreground -socket %t/wsl2-ssh-agent.sock";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = ["default.target"];
    };
  };
}
