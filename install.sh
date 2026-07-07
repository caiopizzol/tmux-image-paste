#!/bin/sh
# install.sh: set up tmux-image-paste one piece at a time, from the Mac.
#
# Usage:
#   ./install.sh local                      Mac server + launchd service
#   ./install.sh tunnel HOST               persistent reverse tunnel to HOST
#   ./install.sh remote HOST              client scripts + token on HOST
#   ./install.sh tmux HOST [--key KEY] [--smart-ctrl-v]
#                                           tmux bindings on HOST (non-TPM)
#
# HOST is an alias from your ~/.ssh/config. Run the four steps in order.

set -eu

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="${IMAGEPASTE_CONFIG_DIR:-$HOME/.config/tmux-image-paste}"
PORT="${IMAGEPASTE_PORT:-47391}"
MARK_OPEN="# >>> tmux-image-paste >>>"
MARK_CLOSE="# <<< tmux-image-paste <<<"

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

need_macos() {
    [ "$(uname)" = "Darwin" ] || { echo "run install.sh from the Mac" >&2; exit 1; }
}

render() { # TEMPLATE DEST [HOST]
    sed -e "s|@@BIN@@|$BIN_DIR|g" -e "s|@@HOME@@|$HOME|g" \
        -e "s|@@HOST@@|${3:-}|g" "$1" > "$2"
}

bootstrap() { # PLIST LABEL
    launchctl bootout "gui/$(id -u)/$2" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$1"
}

install_local() {
    need_macos
    if ! command -v pngpaste >/dev/null 2>&1; then
        command -v brew >/dev/null 2>&1 || { echo "install pngpaste first (no brew found)" >&2; exit 1; }
        brew install pngpaste
    fi
    mkdir -p "$BIN_DIR"
    for f in imagepaste-server imagepaste-doctor imagepaste-token; do
        install -m 755 "$REPO_DIR/bin/$f" "$BIN_DIR/$f"
    done
    "$BIN_DIR/imagepaste-token" init
    if [ "$PORT" != "47391" ]; then
        mkdir -p "$CONFIG_DIR"
        grep -q "^IMAGEPASTE_PORT=" "$CONFIG_DIR/config" 2>/dev/null \
            || echo "IMAGEPASTE_PORT=$PORT" >> "$CONFIG_DIR/config"
    fi
    plist="$HOME/Library/LaunchAgents/dev.tmux-image-paste.server.plist"
    render "$REPO_DIR/launchd/server.plist.tpl" "$plist"
    bootstrap "$plist" "dev.tmux-image-paste.server"
    echo "local install done; next: ./install.sh tunnel HOST"
}

install_tunnel() {
    need_macos
    host="$1"
    sshconf="$HOME/.ssh/config"
    user=$(ssh -G "$host" 2>/dev/null | awk '/^user /{print $2}')
    hostname=$(ssh -G "$host" 2>/dev/null | awk '/^hostname /{print $2}')
    identity=$(ssh -G "$host" 2>/dev/null | awk '/^identityfile /{print $2; exit}')
    [ -n "$hostname" ] || { echo "cannot resolve '$host' via ssh -G" >&2; exit 1; }
    if grep -q "Host ${host}-imagepaste" "$sshconf" 2>/dev/null; then
        echo "ssh alias ${host}-imagepaste already present, leaving it"
    else
        {
            echo ""
            # per-host markers so uninstalling one host's tunnel cannot
            # remove another's block
            echo "$MARK_OPEN $host"
            echo "# dedicated tunnel for tmux-image-paste, supervised by launchd"
            echo "Host ${host}-imagepaste"
            echo "  HostName $hostname"
            echo "  User $user"
            [ -n "$identity" ] && echo "  IdentityFile $identity"
            echo "  IdentitiesOnly yes"
            echo "  BatchMode yes"
            echo "  RemoteForward 127.0.0.1:$PORT 127.0.0.1:$PORT"
            echo "  ExitOnForwardFailure yes"
            echo "  ServerAliveInterval 30"
            echo "  ServerAliveCountMax 3"
            echo "$MARK_CLOSE $host"
        } >> "$sshconf"
    fi
    plist="$HOME/Library/LaunchAgents/dev.tmux-image-paste.tunnel.$host.plist"
    render "$REPO_DIR/launchd/tunnel.plist.tpl" "$plist" "$host"
    bootstrap "$plist" "dev.tmux-image-paste.tunnel.$host"
    echo "tunnel to $host running; next: ./install.sh remote $host"
}

install_remote() {
    need_macos
    host="$1"
    for f in imagepaste-tmux imagepaste-doctor; do
        # shellcheck disable=SC2029
        ssh "$host" "mkdir -p ~/.local/bin && cat > ~/.local/bin/$f && chmod 755 ~/.local/bin/$f" < "$REPO_DIR/bin/$f"
    done
    ssh "$host" "umask 077 && mkdir -p ~/.config/tmux-image-paste && cat > ~/.config/tmux-image-paste/token && chmod 600 ~/.config/tmux-image-paste/token" < "$CONFIG_DIR/token"
    if [ "$PORT" != "47391" ]; then
        # shellcheck disable=SC2029
        ssh "$host" "echo IMAGEPASTE_PORT=$PORT >> ~/.config/tmux-image-paste/config"
    fi
    echo "remote install done; next: ./install.sh tmux $host"
}

install_tmux() {
    need_macos
    host="$1"; shift
    key="F12"; smart=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --key) key="$2"; shift 2 ;;
            --smart-ctrl-v) smart=1; shift ;;
            *) usage ;;
        esac
    done
    block="$MARK_OPEN\nbind-key -n $key run-shell -b \"\$HOME/.local/bin/imagepaste-tmux '#{pane_id}'\""
    [ -n "$smart" ] && block="$block\nbind-key -n C-v run-shell -b \"\$HOME/.local/bin/imagepaste-tmux '#{pane_id}' --forward-on-fail\""
    block="$block\n$MARK_CLOSE"
    # shellcheck disable=SC2029
    ssh "$host" "
        conf=\$HOME/.tmux.conf; [ -f \"\$HOME/.config/tmux/tmux.conf\" ] && conf=\$HOME/.config/tmux/tmux.conf
        touch \"\$conf\"
        perl -0777 -i -pe 's/\n?\Q$MARK_OPEN\E.*?\Q$MARK_CLOSE\E\n?//s' \"\$conf\"
        printf '\n$block\n' >> \"\$conf\"
        tmux source-file \"\$conf\" 2>/dev/null || true
    "
    echo "tmux binding installed on $host: $key${smart:+ + smart Ctrl+V}"
    echo "test: copy a screenshot (Cmd+Ctrl+Shift+4), press $key in a tmux pane on $host"
}

case "${1:-}" in
    local)  install_local ;;
    tunnel) [ $# -ge 2 ] || usage; install_tunnel "$2" ;;
    remote) [ $# -ge 2 ] || usage; install_remote "$2" ;;
    tmux)   [ $# -ge 2 ] || usage; shift; install_tmux "$@" ;;
    *) usage ;;
esac
