#!/usr/bin/env bash
# Forced command for the status panel's runner key (~/.ssh/id_panel_runner on the panel host).
# The key may ONLY do this, set in ~/.ssh/authorized_keys on the target host:
#   restrict,from="<panel-host-ip>",command="/path/to/panel-remote.sh" ssh-ed25519 AAAA... panel-runner
# Commands (from $SSH_ORIGINAL_COMMAND, or argv when run by hand):
#   unhealthy          list containers Docker currently marks unhealthy
#   restart <name>     restart <name>, but only if it is unhealthy right now
# Anything else is refused. Every call is logged to ~/.logs/panel-remote.log.
set -uo pipefail
cmd="${SSH_ORIGINAL_COMMAND:-$*}"
log() { mkdir -p "$HOME/.logs"; echo "$(date -Is) [${SSH_CLIENT:-local}] $*" >> "$HOME/.logs/panel-remote.log"; }
read -r verb name extra <<<"$cmd"
case "$verb" in
  unhealthy)
    docker ps --filter health=unhealthy --format '{{.Names}}'
    ;;
  restart)
    if [ -n "${extra:-}" ] || ! [[ "${name:-}" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$ ]]; then
      log "REFUSED bad name: $cmd"; echo "refused: bad container name"; exit 2
    fi
    h=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$name" 2>/dev/null)
    if [ "$h" != unhealthy ]; then
      log "REFUSED $name is '${h:-not found/no healthcheck}'"; echo "refused: $name is ${h:-not found or has no healthcheck}, not unhealthy"; exit 3
    fi
    log "restart $name"
    docker restart -t 30 "$name" >/dev/null && echo "restarted $name"
    ;;
  *)
    log "REFUSED unknown: $cmd"; echo "refused: only 'unhealthy' or 'restart <name>'"; exit 2
    ;;
esac
