#!/usr/bin/env bash
# Shared octopurs helpers for b8x bin/build, bin/run, and bin/test.

resolve_octopurs_bin() {
  if [[ -n "${OCTOPURS_BIN:-}" ]]; then
    if [[ -x "$OCTOPURS_BIN" ]]; then
      printf '%s\n' "$OCTOPURS_BIN"
      return 0
    fi
    echo "OCTOPURS_BIN is not executable: $OCTOPURS_BIN" >&2
    return 1
  fi
  if [[ -x "$ROOT_DIR/../octopurs/bin/octopurs" ]]; then
    printf '%s\n' "$ROOT_DIR/../octopurs/bin/octopurs"
    return 0
  fi
  if command -v octopurs >/dev/null 2>&1; then
    command -v octopurs
    return 0
  fi
  echo "octopurs compiler not found (checked OCTOPURS_BIN, $ROOT_DIR/../octopurs/bin/octopurs, and PATH)." >&2
  return 1
}

octopurs_default_single_target() {
  if [[ -n "${OCTO_SINGLE_TARGET:-}" ]]; then
    printf '%s\n' "$OCTO_SINGLE_TARGET"
    return 0
  fi
  local env_file="$ROOT_DIR/env/dev/target.env"
  if [[ -f "$env_file" ]]; then
    local val=""
    val="$(grep -E '^[[:space:]]*OCTO_SINGLE_TARGET=' "$env_file" | tail -n 1 | sed 's/^[[:space:]]*OCTO_SINGLE_TARGET=//' | tr -d '[:space:]"'\''')"
    if [[ -n "$val" ]]; then
      printf '%s\n' "$val"
      return 0
    fi
  fi
  return 0
}

octopurs_is_native_single_target() {
  case "${1:-}" in
    go|rust|php|python|erlang) return 0 ;;
    *) return 1 ;;
  esac
}

# Maps a b8x short name (e.g. Api, Worker, Test) or full module name (Inter.Api.Main)
# to the corresponding [entries] key in octopurs.toml.
octopurs_entry_for_module() {
  local raw="$1"
  case "$raw" in
    api|Api|Inter.Api|Inter.Api.Main)
      printf '%s\n' "api"
      ;;
    worker|Worker|Cli.Worker|Inter.Cli.Worker|Inter.Cli.Worker.Main)
      printf '%s\n' "worker"
      ;;
    projection|Projection|Cli.Projection|Inter.Cli.Projection|Inter.Cli.Projection.Main)
      printf '%s\n' "projection"
      ;;
    ping|Ping|Cli.Ping|Inter.Cli.Ping|Inter.Cli.Ping.Main)
      printf '%s\n' "ping"
      ;;
    logic|Logic|Cli.Logic|Inter.Cli.Logic|Inter.Cli.Logic.Main)
      printf '%s\n' "logic"
      ;;
    codegen|CodeGen|Cli.CodeGen|Inter.Cli.CodeGen|Inter.Cli.CodeGen.Main)
      printf '%s\n' "codegen"
      ;;
    tmp|Tmp|Cli.Tmp|Inter.Cli.Tmp|Inter.Cli.Tmp.Main)
      printf '%s\n' "tmp"
      ;;
    test|Test|Test.Main)
      printf '%s\n' "test"
      ;;
    ui|Ui|Inter.Ui|Inter.Ui.Main)
      printf '%s\n' "ui"
      ;;
    *)
      return 1
      ;;
  esac
}
