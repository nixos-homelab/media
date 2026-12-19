# The indexer proxies Prowlarr is set up with. A proxy registers itself here; Prowlarr creates or updates every enabled
# entry through its API, under the tag of the entry, and may reach its workloads
{
  homelab.features.indexer-proxies =
    { lib, ... }:
    {
      options.homelab.indexerProxies = lib.mkOption {
        description = ''
          Indexer proxies of Prowlarr, by the name the entry gets in it. An entry of that name is updated; without one, an
          entry of the same implementation and a name not in this set is taken over.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              enable = lib.mkOption {
                description = "Whether Prowlarr is set up with the proxy.";
                type = lib.types.bool;
                default = true;
              };
              implementation = lib.mkOption {
                description = "Implementation of the proxy in the Prowlarr API.";
                type = lib.types.str;
                example = "FlareSolverr";
              };
              configContract = lib.mkOption {
                description = "Settings contract of the implementation in the Prowlarr API.";
                type = lib.types.str;
                example = "FlareSolverrSettings";
              };
              host = lib.mkOption {
                description = "URL Prowlarr reaches the proxy at.";
                type = lib.types.str;
                example = "http://flaresolverr.flaresolverr:8191/";
              };
              requestTimeout = lib.mkOption {
                description = "How long the proxy may take to answer a request, in seconds.";
                type = lib.types.ints.positive;
                example = 60;
              };
              tag = lib.mkOption {
                description = "Prowlarr tag of the proxy: the indexers with it go through the proxy.";
                type = lib.types.str;
                example = "flaresolverr";
              };
              egress = lib.mkOption {
                description = "Workloads Prowlarr reaches the proxy through.";
                type = lib.types.listOf lib.types.str;
                example = [ "flaresolverr" ];
              };
              healthUrl = lib.mkOption {
                description = ''
                  URL that answers once the proxy is up, or null. Prowlarr tests the proxy as it saves it, so the job of
                  Prowlarr waits up to 5 minutes for this to answer first.
                '';
                type = lib.types.nullOr lib.types.str;
                default = null;
                example = "http://flaresolverr.flaresolverr:8191/health";
              };
            };
          }
        );
        default = { };
      };
    };
}
