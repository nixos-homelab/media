# shellcheck shell=bash
set -eo pipefail

# indexer_proxies URL PROXIES
#
# Creates or updates each proxy of PROXIES, a JSON list of {name, tag, healthUrl, payload}, through the Prowlarr API
# at URL, with the API key in PROWLARR_API_KEY. A proxy that fails leaves the others to go on; the job fails at the
# end, and Kubernetes runs it again with a backoff
indexer_proxies() {
  url=$1
  local proxies=$2
  local names count i proxy name label health payload tag existing id current answer failed=0
  names=$(jq -c 'map(.name)' <<<"$proxies")
  count=$(jq length <<<"$proxies")
  for ((i = 0; i < count; i++)); do
    proxy=$(jq -c ".[$i]" <<<"$proxies")
    name=$(jq -r .name <<<"$proxy")
    label=$(jq -r .tag <<<"$proxy")
    health=$(jq -r '.healthUrl // empty' <<<"$proxy")
    payload=$(jq -c .payload <<<"$proxy")
    # Prowlarr tests the proxy as it saves it, so the proxy has to answer first
    if [[ -n $health ]]; then
      for _ in $(seq 60); do
        curl -sf "$health" >/dev/null && break
        sleep 5
      done
    fi
    if ! tag=$(api GET tag | jq -re --arg label "$label" '.[] | select(.label == $label) | .id'); then
      if ! tag=$(api POST tag -d "$(jq -n --arg label "$label" '{label: $label}')" | jq -re .id); then
        echo "Creating the tag $label in Prowlarr failed" >&2
        failed=1
        continue
      fi
      echo "Created the tag $label in Prowlarr" >&2
    fi
    if ! existing=$(api GET indexerproxy); then
      echo "Listing the indexer proxies of Prowlarr failed: ${existing//$'\n'/ }" >&2
      failed=1
      continue
    fi
    # By name, or else the entry of an earlier setup: same implementation, a name no proxy here has
    current=$(jq -c --arg name "$name" --argjson names "$names" --argjson payload "$payload" 'first(
      (.[] | select(.name == $name)),
      (.[] | select(.implementation == $payload.implementation and (.name | IN($names[]) | not)))
    )' <<<"$existing")
    if [[ -n $current ]]; then
      id=$(jq -r .id <<<"$current")
      # The tags given in the UI stay
      if answer=$(api PUT "indexerproxy/$id" -d "$(jq -c --argjson current "$current" --argjson tag "$tag" \
        '. + {id: $current.id, tags: ($current.tags + [$tag] | unique)}' <<<"$payload")"); then
        echo "Updated the indexer proxy $name in Prowlarr" >&2
      else
        echo "Updating the indexer proxy $name in Prowlarr failed: ${answer//$'\n'/ }" >&2
        failed=1
      fi
    elif answer=$(api POST indexerproxy -d "$(jq -c --argjson tag "$tag" '. + {tags: [$tag]}' <<<"$payload")"); then
      echo "Added the indexer proxy $name to Prowlarr" >&2
    else
      echo "Adding the indexer proxy $name to Prowlarr failed: ${answer//$'\n'/ }" >&2
      failed=1
    fi
  done
  return "$failed"
}

api() {
  local method=$1 path=$2
  shift 2
  curl -sS --fail-with-body -X "$method" "$url/$path" \
    -H 'Content-Type: application/json' \
    -H "X-Api-Key: ${PROWLARR_API_KEY:?}" "$@"
}
