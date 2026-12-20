{
  homelab.features.sabnzbd = import ../_api-key-tile.nix {
    app = "sabnzbd";
    title = "SABnzbd";
    description = "The automated Usenet download tool ";
    port = 8080;
  };
}
