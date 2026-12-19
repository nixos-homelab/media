# shellcheck shell=bash
set -eo pipefail

# download_clients URL KEY_VAR TITLE CLIENTS
#
# Creates or updates each client of CLIENTS, a JSON list of {name, payload, secretFields}, through the arr API at URL,
# with the API key in the variable KEY_VAR. A client that fails, such as one that isn't ready yet, leaves the others
# to go on; the job fails at the end, and Kubernetes runs it again with a backoff
download_clients() {
  url=$1 key_var=$2
  local title=$3 clients=$4
  local names count i client name payload existing id answer failed=0
  names=$(jq -c 'map(.name)' <<<"$clients")
  count=$(jq length <<<"$clients")
  for ((i = 0; i < count; i++)); do
    client=$(jq -c ".[$i]" <<<"$clients")
    name=$(jq -r .name <<<"$client")
    if ! payload=$(jq -c '.payload.fields += (.secretFields | to_entries | map({
      name: .key,
      value: ($ENV[.value] // error("\(.value) is not set"))
    })) | .payload' <<<"$client"); then
      failed=1
      continue
    fi
    if ! existing=$(api GET downloadclient); then
      echo "Listing the download clients of $title failed: ${existing//$'\n'/ }" >&2
      failed=1
      continue
    fi
    # By name, or else the entry of an earlier setup: same implementation, a name no client here has
    id=$(jq -r --arg name "$name" --argjson names "$names" --argjson payload "$payload" 'first(
      (.[] | select(.name == $name)),
      (.[] | select(.implementation == $payload.implementation and (.name | IN($names[]) | not)))
    ) | .id' <<<"$existing")
    if [[ -n $id ]]; then
      if answer=$(api PUT "downloadclient/$id" -d "$(jq -c --argjson id "$id" '. + {id: $id}' <<<"$payload")"); then
        echo "Updated the download client $name in $title" >&2
      else
        echo "Updating the download client $name in $title failed: ${answer//$'\n'/ }" >&2
        failed=1
      fi
    elif answer=$(api POST downloadclient -d "$payload"); then
      echo "Added the download client $name to $title" >&2
    else
      echo "Adding the download client $name to $title failed: ${answer//$'\n'/ }" >&2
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
    -H "X-Api-Key: ${!key_var:?}" "$@"
}
