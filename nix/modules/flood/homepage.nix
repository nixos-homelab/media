{ inputs, self, ... }:
{
  lib,
  config,
  ...
}:
let
  cfg = config.homelab.homepage.integrations.flood;
in
{
  options.homelab.homepage.integrations.flood = {
    enable = lib.mkOption {
      description = "integration of flood with homepage";
      type = lib.types.bool;
      default = config.homelab.flood.enable && config.homelab.homepage.enable;
      defaultText = lib.literalExpression "config.homelab.flood.enable && config.homelab.homepage.enable";
    };
  };
  imports = [
    inputs.homelab-shared.nixosModules.homepage
    self.nixosModules.homepage
  ];
  config = lib.mkIf cfg.enable {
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
      };
    };
    homelab.kubernetes.submodules.instances.homepage.args.allowEgress = [ "flood" ];
  };
}
