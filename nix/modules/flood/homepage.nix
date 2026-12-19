{ inputs, self, ... }:
{ lib, config, ... }:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.flood.enable {
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.Flood = {
        enable = lib.mkDefault true;
        icon = "flood.png";
        description = "rTorrent WebUI";
        href = "https://flood.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "flood";
            url = "http://flood.flood:3000";
            # Prevent issue where an empty body in the login API call causes an error
            username = " ";
            password = " ";
          }
        ];
        egress = [ "flood" ];
      };
    };
  };
}
