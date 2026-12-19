{ lib, ... }:
{
  imports =
    lib.concatMap
      (arr: [
        (lib.mkRemovedOptionModule [
          "homelab"
          "plex"
          "integrations"
          arr
          "enable"
        ] "Set `homelab.${arr}.notificationTargets.\"Plex Media Server\".enable` instead.")
        (lib.mkRemovedOptionModule
          [
            "homelab"
            "plex"
            "integrations"
            arr
            "settings"
          ]
          "Set `homelab.${arr}.notificationEvents` for the events, and the options of the entry `homelab.notificationTargets.\"Plex Media Server\"` for the rest, instead."
        )
      ])
      [
        "sonarr"
        "radarr"
      ]
    ++
      lib.concatMap
        (
          arr:
          map
            (
              option:
              lib.mkRemovedOptionModule [
                "homelab"
                "plex"
                "integrations"
                arr
                "library"
                option
              ] "Set `homelab.plex.libraries.${arr}.${option}` instead."
            )
            [
              "enable"
              "name"
              "language"
            ]
        )
        [
          "sonarr"
          "radarr"
        ];
}
