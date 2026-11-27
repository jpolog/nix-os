# jpolo's SSH hosts, shared by ares and athena.
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "dgx-spark" = {
        hostname = "155.54.180.23";
        port = 25004;
        user = "javierpg";
        identityFile = "~/.ssh/id_um";
        identitiesOnly = true;
        forwardX11 = true;
        forwardAgent = true;
      };
      "um-machine" = {
        hostname = "155.54.180.23";
        port = 25002;
        user = "javierpg";
        identityFile = "~/.ssh/id_um";
        identitiesOnly = true;
      };
      "apollo" = {
        user = "jpolo";
      };
      "jureca" = {
        hostname = "jureca.fz-juelich.de";
        user = "pologambn1";
        identityFile = "~/.ssh/cispa";
      };
      "aws-public" = {
        hostname = "13.222.23.109";
        user = "ec2-user";
        identityFile = "~/.ssh/WebserverKey-PUBLIC-Prac2.pem";
      };
    };
  };
}
