{ inputs, self, ... }:
{ lib, config, ... }:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.radarr.enable {
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.Radarr = {
        enable = lib.mkDefault true;
        icon = "radarr.png";
        description = "Movie library manager";
        href = "https://radarr.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "radarr";
            url = "http://radarr.radarr:7878";
            key = "{{HOMEPAGE_VAR_RADARR_API_KEY}}";
          }
        ];
        egress = [ "radarr" ];
        secrets.radarr-api-key.data.HOMEPAGE_VAR_RADARR_API_KEY = "RADARR_API_KEY";
      };
    };
  };
}
