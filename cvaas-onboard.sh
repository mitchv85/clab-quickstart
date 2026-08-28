#!/usr/bin/env bash
#
# cv-onboard.sh — onboard cEOS-lab nodes in a containerlab topology to CloudVision (CVaaS)
#
# Per node (via docker exec, so no creds / eAPI / inventory needed):
#   1. write the onboarding token to /tmp/cv-onboarding-token
#   2. configure + start the TerminAttr daemon (token-secure auth)
#   3. write memory, then verify the agent is running
#
set -euo pipefail

CVADDR="apiserver.arista.io:443"
CVVRF="MGMT"
LAB=""
TOKEN_FILE=""
WRITE_MEM=1
TOKEN_PATH="/tmp/cv-onboarding-token"
SMASHEXCLUDES="ale,flexCounter,hardware,kni,pulse,strata"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-l <lab>] [-f <tokenfile>] [-a <cvaddr>] [-v <vrf>] [-n] [node ...]

Onboard cEOS-lab nodes in a containerlab topology to CloudVision.
Prompts for the CVaaS onboarding token unless -f is given.

  -l <lab>    containerlab lab name; onboards every cEOS node in it
              (nodes found via docker labels, i.e. clab-<lab>-<node>)
  -f <file>   read the onboarding token from <file> instead of prompting
  -a <addr>   CloudVision address (default: ${CVADDR})
  -v <vrf>    add -cvvrf=<vrf> when Management0 lives in a VRF
  -n          skip 'write memory'
  node ...    explicit container names (skips -l discovery)

Examples:
  $(basename "$0") -l dc1
  $(basename "$0") -l dc1 -v MGMT -f ~/cv-token.txt
  $(basename "$0") clab-dc1-spine1 clab-dc1-leaf1
EOF
  exit "${1:-0}"
}

die() { echo "ERROR: $*" >&2; exit 1; }

while getopts ":l:f:a:v:nh" opt; do
  case $opt in
    l) LAB=$OPTARG ;;
    f) TOKEN_FILE=$OPTARG ;;
    a) CVADDR=$OPTARG ;;
    v) CVVRF=$OPTARG ;;
    n) WRITE_MEM=0 ;;
    h) usage 0 ;;
    *) usage 1 ;;
  esac
done
shift $((OPTIND - 1))

# --- which nodes? -----------------------------------------------------------
NODES=()
if (( $# > 0 )); then
  NODES=("$@")
else
  [[ -n $LAB ]] || die "give -l <lab> or list container names (-h for help)"
  while IFS= read -r n; do NODES+=("$n"); done < <(
    docker ps --filter "label=containerlab=${LAB}" \
              --format '{{.Names}}\t{{.Label "clab-node-kind"}}' \
      | awk -F'\t' '$2 == "ceos" || $2 == "arista_ceos" { print $1 }' | sort
  )
  (( ${#NODES[@]} > 0 )) || die "no running cEOS nodes found for lab '${LAB}'"
fi

# --- token ------------------------------------------------------------------
if [[ -n $TOKEN_FILE ]]; then
  [[ -r $TOKEN_FILE ]] || die "can't read token file: ${TOKEN_FILE}"
  TOKEN=$(<"$TOKEN_FILE")
else
  read -rs -p "CVaaS onboarding token: " TOKEN
  echo
fi
TOKEN=${TOKEN//[[:space:]]/}          # strip newlines / paste cruft
[[ -n $TOKEN ]] || die "empty token"

TA_EXEC="/usr/bin/TerminAttr -smashexcludes=${SMASHEXCLUDES} -cvaddr=${CVADDR} -cvauth=token-secure,${TOKEN_PATH} -taillogs${CVVRF:+ -cvvrf=${CVVRF}}"

# --- per-node onboarding ----------------------------------------------------
onboard() {
  local node=$1 cfg status

  # 1. token -> /tmp/cv-onboarding-token inside the container (mode 600)
  printf '%s\n' "$TOKEN" \
    | docker exec -i "$node" sh -c "umask 077 && cat > ${TOKEN_PATH}" \
    || { echo "  ${node}: FAILED to write token"; return 1; }

  # 2. TerminAttr daemon config (+ write memory)
  cfg="configure
daemon TerminAttr
   exec ${TA_EXEC}
   no shutdown
end"
  if (( WRITE_MEM )); then cfg+=$'\nwrite memory'; fi
  docker exec "$node" Cli -p 15 -c "$cfg" >/dev/null \
    || { echo "  ${node}: FAILED to apply TerminAttr config"; return 1; }

  # 3. verify the agent came up
  status=$(docker exec "$node" Cli -p 15 -c "show daemon TerminAttr" | head -n 1)
  echo "  ${node}: ${status}"
  [[ $status == *running* ]]
}

echo "TerminAttr exec: ${TA_EXEC}"
echo "Onboarding ${#NODES[@]} node(s):"
fail=0
for node in "${NODES[@]}"; do
  onboard "$node" || fail=$((fail + 1))
done
echo

if (( fail > 0 )); then
  echo "${fail} node(s) need a look. TerminAttr log on a node:"
  echo "  docker exec <node> bash -c 'tail -n 30 /var/log/agents/TerminAttr-*'"
  exit 1
fi
echo "All ${#NODES[@]} node(s) running TerminAttr — they should show up in CloudVision's inventory shortly."