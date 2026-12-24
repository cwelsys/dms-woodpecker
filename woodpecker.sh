#!/usr/bin/env bash
set -uo pipefail

url=${WOODPECKER_URL%/}
token=$(timeout 20 sh -c "$WOODPECKER_TOKEN_COMMAND" </dev/null | head -n 1)
if [[ -z $token ]]; then
    echo "The token command returned nothing" >&2
    exit 3
fi

auth() {
    printf 'header = "Authorization: Bearer %s"\n' "$token"
}

case ${1:-} in
stream)
    exec curl -fsSN --connect-timeout 10 -K <(auth) "$url/api/stream/events"
    ;;
snapshot)
    feed=$(curl -fsS --max-time 20 -K <(auth) "$url/api/user/feed" "$url/api/user/feed?latest=true" |
        jq -cs 'map(. // [])
            | [(.[0] // []) | to_entries[] | select(.key < 25 or (.value.status | IN("pending", "running", "blocked", "created", "failure", "error"))) | .value]
                + ((.[1] // []) | map(select(.number)))
            | unique_by(.id)') || exit
    mapfile -t paths < <(jq -r '.[] | "repos/\(.repo_id)/pipelines/\(.number)"' <<<"$feed")
    if ((${#paths[@]} == 0)); then
        echo '[]'
        exit
    fi
    curl -fsS --max-time 30 -K <(auth) "${paths[@]/#/$url/api/}" |
        jq -cs --slurpfile feed <(printf '%s' "$feed") '
            ($feed[0] | map({key: (.id | tostring), value: {id: .repo_id, full_name}}) | from_entries) as $repos
            | map({repo: $repos[.id | tostring], pipeline: .})'
    ;;
*)
    echo "usage: woodpecker.sh stream|snapshot" >&2
    exit 2
    ;;
esac
