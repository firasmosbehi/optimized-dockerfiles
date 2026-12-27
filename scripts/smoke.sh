#!/usr/bin/env bash
# Build and run each example, and check that it actually serves.
# Usage: scripts/smoke.sh [--basic] [--probe "PATH..."] [example-dir...]
# Bash 3.2 compatible: runs on macOS and Linux CI.
set -u

usage() { echo "usage: $0 [--basic] [--probe \"PATH...\"] [example-dir...]" >&2; exit 2; }

variant=opt dockerfile=Dockerfile probes=
while [ $# -gt 0 ]; do
    case $1 in
        --basic) variant=basic dockerfile=Dockerfile.basic ;;
        --probe) [ $# -ge 2 ] || usage; probes=$2; shift ;;
        -*) usage ;;
        *) break ;;
    esac
    shift
done

cd "$(dirname "$0")/.." || exit 2
if [ $# -eq 0 ]; then
    # shellcheck disable=SC2046  # example paths have no spaces
    set -- $(git ls-files '*/Dockerfile' | sed 's|/Dockerfile$||')
    [ $# -gt 0 ] || { echo "no examples found" >&2; exit 2; }
fi

tmp=$(mktemp -d) || exit 2
label="smoke.run=$$-$RANDOM"

remove_containers() {
    local ids
    ids=$(docker ps -aq --filter "label=$label")
    # shellcheck disable=SC2086  # one id per word
    [ -z "$ids" ] || docker rm -fv $ids >/dev/null
}
trap 'remove_containers; rm -rf "$tmp"' EXIT
trap 'exit 130' INT TERM HUP

# Path of the first http URL in the Dockerfile's HEALTHCHECK, "/" if none.
health_path() {
    local path
    path=$(awk 'f || /^[[:space:]]*HEALTHCHECK/ { print; f = /\\[[:space:]]*$/; if (!f) exit }' "$1" 2>/dev/null |
        grep -oE "http://[^\"')[:space:]]+" | head -n 1 | sed -E 's|^http://[^/]*||')
    echo "${path:-/}"
}

# http_code PORT PATH [BODY_FILE] -> status of the published port, 000 if unreachable.
http_code() {
    local addr
    addr=$(docker port "$cid" "$1" 2>/dev/null | head -n 1)
    [ -n "$addr" ] || { echo 000; return; }
    curl -s --noproxy '*' --max-time 5 -o "${3:-/dev/null}" -w '%{http_code}' "http://$addr$2"
}

# First port answering PATH with 2xx, stored in $port.
find_2xx_port() {
    for port in $ports; do
        case $(http_code "$port" "$1") in 2??) return 0 ;; esac
    done
    port=
    return 1
}

# A real gRPC call: the HEALTHCHECK only covers HTTP/1 on 8081. The body is an
# empty message; the status arrives in a trailer, which -D writes out.
grpc_ok() {
    local addr
    addr=$(docker port "$cid" 8080/tcp 2>/dev/null | head -n 1)
    [ -n "$addr" ] || return 1
    printf '\0\0\0\0\0' |
        curl -s --noproxy '*' --max-time 5 --http2-prior-knowledge \
            -H 'content-type: application/grpc' -H 'te: trailers' --data-binary @- \
            -D - -o /dev/null "http://$addr/greeter.Greeter/HealthCheck" |
        grep -q '^grpc-status: 0'
}

fail() {
    echo "FAIL $dir $variant $1"
    if [ -n "$cid" ]; then
        docker logs --tail 40 "$cid" 2>&1
    elif [ -s "$tmp/log" ]; then
        tail -n 40 "$tmp/log"
    fi
    return 1
}

# Every failing step returns explicitly: `set -e` would be ignored here.
smoke() {
    local tag path check publish state deadline p code
    cid='' ports='' port='' publish=''
    : >"$tmp/log"
    [ -f "$dir/$dockerfile" ] || { fail "no $dockerfile"; return 1; }
    tag="smoke/$(basename "$dir"):$variant"
    docker build --load -f "$dir/$dockerfile" -t "$tag" "$dir" >"$tmp/log" 2>&1 || { fail "build failed"; return 1; }

    if [ "$variant" = opt ]; then
        check=$(docker image inspect -f '{{if .Config.Healthcheck}}{{index .Config.Healthcheck.Test 0}}{{end}}' "$tag") ||
            { fail "image inspect failed"; return 1; }
        case $check in ''|NONE) : >"$tmp/log"; fail "no HEALTHCHECK"; return 1 ;; esac
    fi

    ports=$(docker image inspect -f '{{range $p, $_ := .Config.ExposedPorts}}{{println $p}}{{end}}' "$tag" | grep '/tcp$')
    for p in $ports; do publish="$publish -p 127.0.0.1::$p"; done
    [ "$variant" = opt ] || [ -n "$ports" ] || { : >"$tmp/log"; fail "no exposed port"; return 1; }

    set -- --label "$label"
    [ -f "$dir/smoke.env" ] && set -- "$@" --env-file "$dir/smoke.env"
    [ "$variant" = opt ] && set -- "$@" --health-interval=2s --health-retries=60 --health-start-period=0s
    # shellcheck disable=SC2086  # $publish is a list of flags
    cid=$(docker run -d "$@" $publish "$tag" 2>"$tmp/log") || { cid=; fail "docker run failed"; return 1; }

    path=$(health_path "$dir/Dockerfile")
    deadline=$((SECONDS + 120))
    while :; do
        state=$(docker inspect -f '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$cid") ||
            { fail "inspect failed"; return 1; }
        case $state in running*) ;; *) fail "container exited"; return 1 ;; esac
        if [ "$variant" = opt ]; then
            [ "$state" = "running healthy" ] && break
        else
            find_2xx_port "$path" && break
        fi
        if [ "$SECONDS" -ge "$deadline" ]; then
            if [ "$variant" = opt ]; then fail "not healthy after 120s"; else fail "no 2xx from $path after 120s"; fi
            return 1
        fi
        sleep 2
    done

    case $dir in
        *dotnet/grpc) grpc_ok || { fail "no gRPC reply on 8080"; return 1; } ;;
    esac

    # Probe before stopping; print after the PASS line.
    : >"$tmp/probes"
    if [ -n "$probes" ]; then
        [ -n "$port" ] || find_2xx_port "$path"
        set -f
        for p in $probes; do
            code=000
            : >"$tmp/body"
            for check in ${port:-$ports}; do
                code=$(http_code "$check" "$p" "$tmp/body")
                [ "$code" = 000 ] || break
            done
            printf '%s %s %s\n' "$p" "$code" \
                "$(LC_ALL=C tr '\r\n' '  ' <"$tmp/body" | LC_ALL=C sed -E 's/[0-9]{9,}/N/g')" >>"$tmp/probes"
        done
        set +f
    fi

    if [ "$variant" = opt ]; then
        [ "$(docker inspect -f '{{.State.Running}}' "$cid")" = true ] || { fail "exited before stop"; return 1; }
        docker stop -t 10 "$cid" >/dev/null || { fail "docker stop failed"; return 1; }
        code=$(docker inspect -f '{{.State.ExitCode}}' "$cid") || { fail "inspect failed"; return 1; }
        [ "$code" != 137 ] || { fail "killed on stop (exit 137)"; return 1; }
    fi

    echo "PASS $dir $variant"
    cat "$tmp/probes"
}

status=0
for dir in "$@"; do
    dir=${dir%/}
    smoke || status=1
    remove_containers
done
exit $status
