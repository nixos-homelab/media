{ lib, ... }:
{
  imports =
    lib.concatMap
      (arr: [
        (lib.mkRemovedOptionModule [
          "homelab"
          "prowlarr"
          "integrations"
          arr
          "enable"
        ] "Set `homelab.prowlarr.applications.${arr}.enable` instead.")
        (lib.mkRemovedOptionModule [
          "homelab"
          "prowlarr"
          "integrations"
          arr
          "settings"
        ] "Set the options of the entry `homelab.arrs.${arr}.application` instead.")
      ])
      [
        "sonarr"
        "radarr"
      ];
}
