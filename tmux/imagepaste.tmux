#!/usr/bin/env bash
# TPM plugin entry point. Options (set in .tmux.conf before running TPM):
#   set -g @imagepaste-key F12           # key that pastes (root table)
#   set -g @imagepaste-smart-ctrl-v on   # opt-in: Ctrl+V pastes when the
#                                        # Mac clipboard has an image,
#                                        # otherwise forwards a real Ctrl+V

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

get_option() {
    local value
    value="$(tmux show-option -gqv "$1")"
    echo "${value:-$2}"
}

# prefer the sibling script (TPM checkout), fall back to PATH
CLIENT="$CURRENT_DIR/../bin/imagepaste-tmux"
[ -x "$CLIENT" ] || CLIENT="imagepaste-tmux"

KEY="$(get_option @imagepaste-key F12)"
SMART="$(get_option @imagepaste-smart-ctrl-v off)"

tmux bind-key -n "$KEY" run-shell -b "$CLIENT '#{pane_id}'"

if [ "$SMART" = "on" ]; then
    tmux bind-key -n C-v run-shell -b "$CLIENT '#{pane_id}' --forward-on-fail"
fi
