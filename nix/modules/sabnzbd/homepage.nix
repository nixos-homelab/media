{ inputs, self, ... }:
{ lib, config, ... }:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.sabnzbd.enable {
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.SABnzbd = {
        enable = lib.mkDefault true;
        icon = "sabnzbd.png";
        description = "The automated Usenet download tool ";
        href = "https://sabnzbd.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "sabnzbd";
            url = "http://sabnzbd.sabnzbd:8080";
            key = "{{HOMEPAGE_VAR_SABNZBD_API_KEY}}";
          }
        ];
        egress = [ "sabnzbd" ];
        secrets.sabnzbd-api-key.data.HOMEPAGE_VAR_SABNZBD_API_KEY = "SABNZBD_API_KEY";
      };
    };
  };
}
