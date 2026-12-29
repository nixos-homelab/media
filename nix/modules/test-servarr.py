# Plex never becomes available here (see expected_down), so its API key, read from the workload, can't be fetched
PLEX_KEY = frozenset({"PLEX_API_KEY"})
# The servarr apps wait for their databases, which the first runs make, so their keys may not be readable yet
SERVARR_KEYS = frozenset({"PROWLARR_API_KEY", "RADARR_API_KEY", "SABNZBD_API_KEY", "SONARR_API_KEY"})

SERVARR = ["prowlarr", "radarr", "sonarr"]


def check_servarr_schemas():
    pg = "k3s kubectl -n postgresql"
    # Both databases of each app hold its schema, the log database a hyphen in its name
    for app in SERVARR:
        for db in [app, f"{app}-log"]:
            nas.succeed(
                f"{pg} exec deploy/postgresql -- psql -h /run/postgresql -U postgres -d {db} -tAc"
                " 'SELECT 1 FROM \"VersionInfo\" LIMIT 1' | grep -qx 1"
            )
