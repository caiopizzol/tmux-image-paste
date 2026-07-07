# tmux-image-paste

Paste macOS screenshots into Claude Code, Codex, or any remote CLI app running inside tmux.

Press a key in a remote tmux pane; the current Mac clipboard image is saved on the remote machine and its path is typed into the pane — exactly the input format AI coding agents accept for images.

```
Mac:         Cmd+Ctrl+Shift+4        (screenshot to clipboard)
Remote tmux: F12
Pane types:  /home/me/incoming/clipboard/clip-20260707T101029Z-96e0f7f9.png
```

Why this exists: over SSH, native paste can't work. Cmd+V types a Mac-local path that is dead on the remote, and Ctrl+V makes the remote app try to read a Linux clipboard that doesn't exist (the classic `X11 server connection timed out`). This tool makes image paste deterministic instead.

How it works: a small server on the Mac serves the clipboard image on `127.0.0.1` behind a token. A launchd-supervised SSH reverse tunnel makes it reachable from the remote at `127.0.0.1:47391`. A tmux key binding fetches the image, validates it, saves it, and types the path into the pane that pressed the key.

## Install

Requirements: macOS with Homebrew (for [`pngpaste`](https://github.com/jcsalterego/pngpaste)), OpenSSH access to a Linux remote running tmux, `curl` on the remote.

From the Mac, four steps (`mybox` is your `~/.ssh/config` alias):

```sh
git clone https://github.com/caiopizzol/tmux-image-paste
cd tmux-image-paste
./install.sh local          # Mac server + launchd service + token
./install.sh tunnel mybox   # persistent reverse tunnel (launchd)
./install.sh remote mybox   # client script + token on the remote
./install.sh tmux mybox     # F12 binding in the remote tmux
```

Each step is idempotent and `./uninstall.sh` reverses each one.

TPM users can replace the last step with a plugin line in the remote `.tmux.conf`:

```tmux
set -g @plugin 'caiopizzol/tmux-image-paste'
```

## Usage

1. Copy a screenshot on the Mac: **Cmd+Ctrl+Shift+4** (the Ctrl puts it on the clipboard; without it the shot goes to a Desktop file).
2. Press **F12** in any tmux pane on the remote.
3. The image path appears in the pane, ready to submit.

Failures show a one-line reason in the tmux status bar (`no image on Mac clipboard`, `tunnel down`, `bad token`, `not armed`).

## Configure

tmux options (with TPM, set before the plugin line; with `install.sh tmux`, use `--key`/`--smart-ctrl-v`):

```tmux
set -g @imagepaste-key F12          # paste key (tmux root table)
set -g @imagepaste-smart-ctrl-v on  # opt-in, see below
```

Smart Ctrl+V makes plain **Ctrl+V** behave like a native Mac paste: if the Mac clipboard has an image it pastes the path, otherwise the app receives a normal Ctrl+V (vim visual-block etc. keep working). It is opt-in because it claims a key many programs use.

Everything else lives in `~/.config/tmux-image-paste/config` (`KEY=VALUE`, both machines, environment overrides):

| Key | Default | Where |
|---|---|---|
| `IMAGEPASTE_PORT` | `47391` | both |
| `IMAGEPASTE_MODE` | `always` (`armed` = one successful paste per explicit `imagepaste-server arm`) | Mac |
| `IMAGEPASTE_READ_IMAGE_CMD` | `pngpaste` (any command that writes a PNG to `$1`) | Mac |
| `IMAGEPASTE_SAVE_DIR` | `~/incoming/clipboard` | remote |

Rotate the shared token anytime with `imagepaste-token rotate mybox`.

## Troubleshooting

Run `imagepaste-doctor` on either machine — it checks the pieces reachable from the machine it runs on. Over non-interactive ssh, use the full path (`~/.local/bin` is often not on that PATH):

```sh
ssh mybox '~/.local/bin/imagepaste-doctor'
```

The paste log on the remote is the source of truth (`~/.local/state/tmux-image-paste.log`):

- **no log line after the keypress** — tmux never saw the key. Your terminal may consume it locally (cmux, for example, claims Ctrl+b as its own prefix, which is why the default binding avoids prefix keys).
- **`outcome=fail reason=...`** — the bridge answered; the reason names the broken link (`tunnel down`, `no image`, `bad token`, `not armed`).
- **`outcome=success`** — the bridge worked; if nothing was typed, the receiving app mishandled the input.

If a pasted path starts with `/var/folders/...` or `/Users/...`, it was typed by a Mac-side handler (terminal paste helper, Finder drag-and-drop), not by this tool — those paths don't exist on the remote. Real paths look like `~/incoming/clipboard/clip-*.png`.

## Security model

Your clipboard regularly contains secrets, and this tool bridges it to another machine. Read [SECURITY.md](SECURITY.md) before installing. Short version: fine for a personal server you trust, not for shared machines; for anything in between, set `IMAGEPASTE_MODE=armed` so the Mac serves exactly one image per explicit `imagepaste-server arm`.

## Prior art

[lemonade](https://github.com/lemonade-command/lemonade), [piknik](https://github.com/jedisct1/piknik), and OSC 52 handle remote *text* clipboards well. Terminal file-transfer tools (kitty's `transfer`, iTerm2's `it2ul`, trzsz) move files but don't bridge the live image clipboard into a typed remote path. This tool exists for that last step — the one AI agent CLIs need.

## License

[MIT](LICENSE)
