# shellcheck shell=bash
set -eo pipefail

# notification_targets URL KEY_VAR TITLE TARGETS
#
# Creates or updates each target of TARGETS, a JSON list of {name, payload, secretFields}, through the arr API at URL,
# with the API key in the variable KEY_VAR. A target that fails, such as one that isn't ready yet, leaves the others
# to go on; the job fails at the end, and Kubernetes runs it again with a backoff
notification_targets() {
  url=$1 key_var=$2
  local title=$3 targets=$4
  local names count i target name payload existing id answer failed=0
  names=$(jq -c 'map(.name)' <<<"$targets")
  count=$(jq length <<<"$targets")
  for ((i = 0; i < count; i++)); do
    target=$(jq -c ".[$i]" <<<"$targets")
    name=$(jq -r .name <<<"$target")
    if ! payload=$(jq -c '.payload.fields += (.secretFields | to_entries | map({
      name: .key,
      value: ($ENV[.value] // error("\(.value) is not set"))
    })) | .payload' <<<"$target"); then
      failed=1
      continue
    fi
    if ! existing=$(api GET notification); then
      echo "Listing the notification targets of $title failed: ${existing//$'\n'/ }" >&2
      failed=1
      continue
    fi
    # By name, or else the connection of an earlier setup: same implementation, a name no target here has
    id=$(jq -r --arg name "$name" --argjson names "$names" --argjson payload "$payload" 'first(
      (.[] | select(.name == $name)),
      (.[] | select(.implementation == $payload.implementation and (.name | IN($names[]) | not)))
    ) | .id' <<<"$existing")
    if [[ -n $id ]]; then
      if answer=$(api PUT "notification/$id" -d "$(jq -c --argjson id "$id" '. + {id: $id}' <<<"$payload")"); then
        echo "Updated the notification target $name in $title" >&2
      else
        echo "Updating the notification target $name in $title failed: ${answer//$'\n'/ }" >&2
        failed=1
      fi
    elif answer=$(api POST notification -d "$payload"); then
      echo "Added the notification target $name to $title" >&2
    else
      echo "Adding the notification target $name to $title failed: ${answer//$'\n'/ }" >&2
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
