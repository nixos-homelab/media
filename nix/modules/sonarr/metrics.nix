# The metrics of Sonarr: an exportarr sidecar while Alloy runs, and its monitor
{
  homelab.features.sonarr =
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
      options.homelab.sonarr.metrics.enable = lib.mkOption {
        description = "Whether Alloy scrapes Sonarr's metrics, and runs its exportarr sidecar.";
        type = lib.types.bool;
        default = config.homelab.alloy.present;
        defaultText = lib.literalExpression "config.homelab.alloy.present";
      };
      config = lib.mkIf (config.homelab.sonarr.enable && config.homelab.sonarr.metrics.enable) (
        lib.mkMerge [
          {
            homelab.alloy.monitors.sonarr = {
              podPort = exportarr.port;
            };
          }
          (lib.mkIf config.homelab.alloy.present {
            homelab.cluster.images = [ exportarr.image ];
            homelab.kubernetes.submodules.instances.sonarr.config = {
              kubernetes.resources = {
                deployments.sonarr.spec.template = {
                  # The sidecar sorts first, where kubectl logs and exec would go without -c
                  metadata.annotations."kubectl.kubernetes.io/default-container" = "sonarr";
                  spec.containers.exportarr = exportarr.container {
                    app = "sonarr";
                    url = "http://127.0.0.1:8989";
                    dataPath = "/data";
                    config = "config.xml";
                  };
                };
                services.sonarr.spec.ports.metrics.port = exportarr.port;
              };
            };
          })
        ]
      );
    };
}
