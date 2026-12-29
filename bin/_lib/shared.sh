#!/usr/bin/env bash

ROOT_DIR=${ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)} && export ROOT_DIR

# Envs
export CMD_NAME=${0##*/}

## Docker
if command -v docker &>/dev/null && [[ -x "$ROOT_DIR/bin/docker/socket/path/docker.socket.path" ]]; then
  export DOCKER_CONTEXT_SOCK=$("$ROOT_DIR/bin/docker/socket/path/docker.socket.path")
fi

## Utils
export BLACK='\033[0;30'
export RED='\033[0;31m'
export GREEN='\033[0;32m'
export ORANGE='\033[0;33m'
export BLUE='\033[0;34m'
export PURPLE='\033[0;35m'
export CYAN='\033[0;36m'
export LIGHT_GRAY='\033[0;37m'
export BOLD='\033[1m'
export BOLD_BLACK='\033[1;30m'
export BOLD_RED='\033[1;31m'
export BOLD_GREEN='\033[1;32m'
export BOLD_ORANGE='\033[1;33m'
export BOLD_BLUE='\033[1;34m'
export BOLD_PURPLE='\033[1;35m'
export BOLD_CYAN='\033[1;36m'
export BOLD_LIGHT_GRAY='\033[1;37m'
export NC='\033[0m' # No Color

# Functions
sux() { printf "${BOLD_GREEN}${@}\n${NC}"; }
err() { printf "${BOLD_RED}${@}\n${NC}" 1>&2; }
wrn() { printf "${BOLD_ORANGE}${@}\n${NC}" 1>&2; }

child_bin() {
  local prev_is_child="${IS_CHILD:-0}"
  export IS_CHILD=1
  local cmd="$1"
  shift
  if [[ "$cmd" != "$ROOT_DIR/bin/"* ]]; then
    cmd="$ROOT_DIR/bin/$cmd"
  fi
  "$cmd" "$@"
  local exit_code=$?
  export IS_CHILD="$prev_is_child"
  return $exit_code
}

indocker() {
  # shellcheck disable=SC2046
  # $? means the exit code of the last command
  echo `[ ! -f /.dockerenv ]` $?
}
