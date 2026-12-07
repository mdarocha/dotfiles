{ pkgs, lib, ... }:
{
  home.packages = [ pkgs.glab ];

  programs.git.settings = {
    credential."https://gitlab.com".helper = "!${lib.getExe pkgs.glab} auth git-credential";
    # glab's credential helper only handles HTTPS auth; see gh's rewrite in default.nix.
    url."https://gitlab.com/".insteadOf = "git@gitlab.com:";
  };
}
