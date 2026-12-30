#!/bin/bash
#
# This will fail if the loops of run.sh are broken and stopped for some reason
#
# Required envs:
#   - $SOURCE (e.g. docs/public, app...)
#   - $MAX_PULL_DURATION
#

if [[ "$PAUSE" == "1" ]]; then
    exit 0
fi

target_dir=b8x
if [[ "$SOURCE" != "" ]]; then
    target_dir=b8x/$SOURCE
fi

trace_file="${CTL_TRACE_FILE:-/var/www/$target_dir/var/.last_pull}"
current_container="${CTL_CONTAINER_ID:-$(cat /etc/hostname 2>/dev/null || hostname)}"

if [ ! -f "$trace_file" ]; then
    exit 1
fi

. <(sed -e 's/^/export /g' "$trace_file" 2>/dev/null) &>/dev/null

# Require a completed pull written by THIS container instance so a freshly
# started ctl container does not become prematurely healthy from the previous
# container's .last_pull timestamp (which would immediately cancel Docker's
# healthcheck start_period during a long cold/clean build).
if [ -z "$LAST_PULL_CONTAINER_ID" ] || [ "$LAST_PULL_CONTAINER_ID" != "$current_container" ]; then
    exit 1
fi

if [[ ! "$LAST_PULL_ENDED_AT_TS" =~ ^[0-9]+$ ]]; then
    exit 1
fi

now="$(date +%s)"
diff=$(( now - LAST_PULL_ENDED_AT_TS ))

if [ "$diff" -gt $(( 15 + ${MAX_PULL_DURATION:-300} )) ]; then
    exit 1
fi

exit 0
