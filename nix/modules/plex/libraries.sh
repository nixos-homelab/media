# shellcheck shell=bash
set -eo pipefail

# libraries LIBRARIES
#
# Creates the library section of each of LIBRARIES, a JSON list of {name, locations, path}, through the Plex API with
# the token in PLEX_API_KEY: a POST to its path, unless a section has any of its locations already. Never changes or
# removes a section. A library that fails leaves the others to go on; the job fails at the end, and Kubernetes runs it
# again with a backoff
libraries() {
  local libraries=$1
  local count i library name sections present failed=0
  count=$(jq length <<<"$libraries")
  for ((i = 0; i < count; i++)); do
    library=$(jq -c ".[$i]" <<<"$libraries")
    name=$(jq -r .name <<<"$library")
    if ! sections=$(plex GET /library/sections); then
      echo "Listing the library sections of Plex failed" >&2
      failed=1
      continue
    fi
    if ! present=$(jq -r --argjson wanted "$(jq -c .locations <<<"$library")" \
      '[.MediaContainer.Directory[]?.Location[]?.path | rtrimstr("/")] as $have
        | $wanted[] | select(rtrimstr("/") as $p | $have | index($p))' <<<"$sections"); then
      echo "Reading the library sections of Plex failed" >&2
      failed=1
    elif [[ -n $present ]]; then
      echo "Plex has a library section with $present already, leaving the sections as they are" >&2
    elif plex POST "$(jq -r .path <<<"$library")" >/dev/null; then
      echo "Created the Plex library section $name" >&2
    else
      echo "Creating the Plex library section $name failed" >&2
      failed=1
    fi
  done
  return "$failed"
}

plex() {
  local method=$1 path=$2
  curl --insecure -sfX "$method" "https://plex.plex:32400$path" \
    -H 'Accept: application/json' \
    -H "X-Plex-Token: ${PLEX_API_KEY:?}"
}
