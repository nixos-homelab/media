# What Sonarr, Radarr and Prowlarr state about themselves for the download clients: each enabled arr sets its entry,
# and the clients read them (the fields of a registered client, the categories a client creates)
{ ... }:
{ lib, ... }:
{
  # https://github.com/hercules-ci/flake-parts/pull/251
  key = "${toString __curPos.file}#modules.nixos.arrs";
  options.homelab.arrs = lib.mkOption {
    description = "The enabled arrs, by name.";
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            enable = lib.mkOption {
              description = "Whether the download clients are set up for the arr.";
              type = lib.types.bool;
              default = true;
            };
            name = lib.mkOption {
              description = "Name of the arr.";
              type = lib.types.str;
              default = name;
              defaultText = lib.literalMD "the attribute name";
              readOnly = true;
            };
            category = lib.mkOption {
              description = "Category the arr files its downloads under in a download client.";
              type = lib.types.str;
              example = "tv";
            };
            categoryField = lib.mkOption {
              description = "Settings field the arr keeps the category of a download client in.";
              type = lib.types.str;
              example = "tvCategory";
            };
          };
        }
      )
    );
    default = { };
  };
}
