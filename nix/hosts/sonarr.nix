{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.sonarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
