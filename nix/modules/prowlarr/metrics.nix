# The metrics of Prowlarr: an exportarr sidecar while Alloy runs, and its monitor
{
  homelab.features.prowlarr =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      exportarr = import ../_exportarr.nix { inherit pkgs lib; };
    in
    {
      options.homelab.prowlarr.metrics.enable = lib.mkOption {
        description = "Whether Alloy scrapes Prowlarr's metrics, and runs its exportarr sidecar.";
        type = lib.types.bool;
        default = config.homelab.alloy.present;
        defaultText = lib.literalExpression "config.homelab.alloy.present";
      };
      config = lib.mkIf (config.homelab.prowlarr.enable && config.homelab.prowlarr.metrics.enable) (
        lib.mkMerge [
          { homelab.alloy.monitors.prowlarr.podPort = exportarr.port; }
          (lib.mkIf config.homelab.alloy.present {
            homelab.cluster.images = [ exportarr.image ];
            homelab.kubernetes.submodules.instances.prowlarr.config.submodules.instances.prowlarr.config =
              exportarr.sidecar
                {
                  app = "prowlarr";
                  appPort = 9696;
                  config = "config.xml";
                };
          })
        ]
      );
    };
}
