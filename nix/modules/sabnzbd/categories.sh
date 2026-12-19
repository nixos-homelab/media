# shellcheck shell=bash
set -eo pipefail

# create_categories URL CATEGORY...
#
# Creates each CATEGORY in SABnzbd at URL, with the API key in SABNZBD_API_KEY, once SABnzbd answers. set_config leaves
# a category that exists as it is
create_categories() {
  local url=$1 category
  shift
  for _ in $(seq 60); do
    curl -sf "$url/api?mode=version" >/dev/null && break
    sleep 5
  done
  for category; do
    if curl -sfG "$url/api" --data-urlencode "apikey=${SABNZBD_API_KEY:?}" -d mode=set_config -d section=categories \
      --data-urlencode "name=$category" -d output=json >/dev/null; then
      echo "Set up the SABnzbd category $category" >&2
    else
      echo "Setting up the SABnzbd category $category failed" >&2
      return 1
    fi
  done
}
