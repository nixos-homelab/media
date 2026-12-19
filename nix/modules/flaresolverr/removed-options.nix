{ lib, ... }:
let
  removed =
    option:
    lib.mkRemovedOptionModule [
      "homelab"
      "flaresolverr"
      "integrations"
      "prowlarr"
      option
    ];
in
{
  imports = [
    (removed "enable" "Set `homelab.prowlarr.indexerProxies.FlareSolverr.enable` instead.")
    (removed "tag" "Set `homelab.indexerProxies.FlareSolverr.tag` instead.")
    (removed "requestTimeout" "Set `homelab.indexerProxies.FlareSolverr.requestTimeout` instead.")
  ];
}
