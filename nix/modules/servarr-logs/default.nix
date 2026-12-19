# The log format of Sonarr, Radarr and Prowlarr (NLog on stdout): `[Level] Component: message`, an exception's lines
# after it. Imported by the default.nix of each
{ inputs, ... }:
{
  homelab.features.servarr-logs =
    { ... }:
    {
      imports = [ inputs.homelab-monitoring.nixosModules.alloy-contract ];
      config.homelab.alloy.logs.formats.servarr = {
        firstline = "^\\[(?:Trace|Debug|Info|Warn|Error|Fatal)\\] ";
        stages = ''
          stage.regex {
            expression = "^\\[(?P<level>[A-Za-z]+)\\] (?P<component>[\\w.]+): (?s)(?P<message>.*)$"
          }
        '';
      };
    };
}
