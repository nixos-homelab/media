{ lib, ... }:
{
  imports =
    lib.concatMap
      (arr: [
        (lib.mkRemovedOptionModule [
          "homelab"
          "flood"
          "integrations"
          arr
          "enable"
        ] "Set `homelab.${arr}.downloadClients.Flood.enable` instead.")
        (lib.mkRemovedOptionModule [
          "homelab"
          "flood"
          "integrations"
          arr
          "settings"
        ] "Set the options of the entry `homelab.downloadClients.Flood` instead, such as its `priority`.")
      ])
      [
        "sonarr"
        "radarr"
        "prowlarr"
      ];
}
