# shellcheck shell=bash
set -eo pipefail

# applications URL APPLICATIONS
#
# Creates or updates each application of APPLICATIONS, a JSON list of {name, payload, secretFields}, through the
# Prowlarr API at URL, with the API key in PROWLARR_API_KEY. An application that fails leaves the others to go on; the
# job fails at the end, and Kubernetes runs it again with a backoff
applications() {
  url=$1
  local applications=$2
  local names count i application name payload existing id answer failed=0
  names=$(jq -c 'map(.name)' <<<"$applications")
  count=$(jq length <<<"$applications")
  for ((i = 0; i < count; i++)); do
    application=$(jq -c ".[$i]" <<<"$applications")
    name=$(jq -r .name <<<"$application")
    if ! payload=$(jq -c '.payload.fields += (.secretFields | to_entries | map({
      name: .key,
      value: ($ENV[.value] // error("\(.value) is not set"))
    })) | .payload' <<<"$application"); then
      failed=1
      continue
    fi
    if ! existing=$(api GET applications); then
      echo "Listing the applications of Prowlarr failed: ${existing//$'\n'/ }" >&2
      failed=1
      continue
    fi
    # By name, or else the entry of an earlier setup: same implementation, a name no application here has
    id=$(jq -r --arg name "$name" --argjson names "$names" --argjson payload "$payload" 'first(
      (.[] | select(.name == $name)),
      (.[] | select(.implementation == $payload.implementation and (.name | IN($names[]) | not)))
    ) | .id' <<<"$existing")
    if [[ -n $id ]]; then
      if answer=$(api PUT "applications/$id" -d "$(jq -c --argjson id "$id" '. + {id: $id}' <<<"$payload")"); then
        echo "Updated the application $name in Prowlarr" >&2
      else
        echo "Updating the application $name in Prowlarr failed: ${answer//$'\n'/ }" >&2
        failed=1
      fi
    elif answer=$(api POST applications -d "$payload"); then
      echo "Added the application $name to Prowlarr" >&2
    else
      echo "Adding the application $name to Prowlarr failed: ${answer//$'\n'/ }" >&2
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
