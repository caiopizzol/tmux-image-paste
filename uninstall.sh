#!/bin/sh
# uninstall.sh: remove tmux-image-paste piece by piece, from the Mac.
#
# Usage:
#   ./uninstall.sh local          stop server service, remove Mac scripts
#   ./uninstall.sh tunnel HOST    stop tunnel, remove ssh config block
#   ./uninstall.sh remote HOST    remove client scripts + token on HOST
#   ./uninstall.sh tmux HOST      remove tmux bindings on HOST
#
# Saved images in ~/incoming/clipboard and tokens on the Mac are left in
# place; delete those yourself if you want them gone.

set -eu

BIN_DIR="$HOME/.local/bin"
MARK_OPEN="# >>> tmux-image-paste >>>"
MARK_CLOSE="# <<< tmux-image-paste <<<"

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

case "${1:-}" in
    local)
        launchctl bootout "gui/$(id -u)/dev.tmux-image-paste.server" 2>/dev/null || true
        rm -f "$HOME/Library/LaunchAgents/dev.tmux-image-paste.server.plist"
        rm -f "$BIN_DIR/imagepaste-server" "$BIN_DIR/imagepaste-doctor" "$BIN_DIR/imagepaste-token"
        echo "local uninstall done (token kept in ~/.config/tmux-image-paste)"
        ;;
    tunnel)
        [ $# -ge 2 ] || usage
        host="$2"
        launchctl bootout "gui/$(id -u)/dev.tmux-image-paste.tunnel.$host" 2>/dev/null || true
        rm -f "$HOME/Library/LaunchAgents/dev.tmux-image-paste.tunnel.$host.plist"
        # per-host markers: only this host's block is removed
        perl -0777 -i -pe "s/\n?\Q$MARK_OPEN $host\E.*?\Q$MARK_CLOSE $host\E\n?//s" "$HOME/.ssh/config"
        echo "tunnel to $host removed"
        ;;
    remote)
        [ $# -ge 2 ] || usage
        ssh "$2" 'rm -f ~/.local/bin/imagepaste-tmux ~/.local/bin/imagepaste-doctor; rm -rf ~/.config/tmux-image-paste ~/.local/state/tmux-image-paste.log'
        echo "remote uninstall done on $2 (saved images kept)"
        ;;
    tmux)
        [ $# -ge 2 ] || usage
        # shellcheck disable=SC2029
        ssh "$2" "
            conf=\$HOME/.tmux.conf; [ -f \"\$HOME/.config/tmux/tmux.conf\" ] && conf=\$HOME/.config/tmux/tmux.conf
            perl -0777 -i -pe 's/\n?\Q$MARK_OPEN\E.*?\Q$MARK_CLOSE\E\n?//s' \"\$conf\" 2>/dev/null || true
            tmux source-file \"\$conf\" 2>/dev/null || true
        "
        echo "tmux bindings removed on $2 (restart tmux server to clear live bindings)"
        ;;
    *) usage ;;
esac
