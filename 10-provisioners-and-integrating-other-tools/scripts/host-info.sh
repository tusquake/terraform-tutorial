#!/bin/sh
# Contract of the "external" data source:
#   stdin : a JSON object (the "query")
#   stdout: ONE flat JSON object, string values only
#   exit  : 0 for success; any other code makes the plan fail,
#           and stderr is shown to the user as the error message.
#
# This demo avoids needing "jq": it reads the query but only echoes a fixed key.
INPUT=$(cat)
case "$INPUT" in
  *label*) LABEL="seen" ;;
  *) LABEL="missing" ;;
esac
printf '{"label_echo":"%s","kernel":"%s"}\n' "$LABEL" "$(uname -s)"
