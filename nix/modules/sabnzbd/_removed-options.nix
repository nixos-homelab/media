{ lib, ... }:
{
  imports =
    lib.concatMap
      (arr: [
        (lib.mkRemovedOptionModule [
          "homelab"
          "sabnzbd"
          "integrations"
          arr
          "enable"
        ] "Set `homelab.${arr}.downloadClients.SABnzbd.enable` instead.")
        (lib.mkRemovedOptionModule
          [
            "homelab"
            "sabnzbd"
            "integrations"
            arr
            "settings"
          ]
          "Set the options of the entry `homelab.downloadClients.SABnzbd` instead, such as its `priority`, and the category in `homelab.arrs.${arr}.category`."
        )
      ])
      [
        "sonarr"
        "radarr"
        "prowlarr"
      ];
}
