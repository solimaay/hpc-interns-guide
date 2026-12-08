#!/usr/bin/env bash
# fault-status - are you done with the troubleshooting exercise on this node?
# You do not need sudo for this.
#
#   fault-status            check whether the planted problem is fixed
#   fault-status --ticket   show the ticket (the user's complaint) again
#   fault-status --hint     a nudge, if you are stuck
#
# Exit code: 0 = fixed, 1 = not fixed yet, 2 = nothing planted.

case "${1:-}" in
  --ticket) exec inject-fault --ticket ;;
  --hint)   exec inject-fault --hint ;;
esac

inject-fault --check
rc=$?
if [ "$rc" -eq 0 ]; then
  echo
  echo "Before you move on, write your note for the ticket:"
  echo "  1. what the user reported       3. the root cause"
  echo "  2. what you checked, in order   4. what you changed to fix it"
elif [ "$rc" -eq 1 ]; then
  echo "Need the ticket again? fault-status --ticket     A nudge? fault-status --hint"
fi
exit "$rc"
