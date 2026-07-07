# Security model

tmux-image-paste bridges your Mac clipboard — which regularly contains passwords, tokens, and private screenshots — to a remote machine. Install it only where that trade is acceptable.

## What the design guarantees

- The Mac server binds to `127.0.0.1` only. The sole remote path to it is the SSH reverse tunnel, which also binds to the remote's loopback.
- Every request needs the shared token (constant-time comparison, re-read per request). The token travels to `curl` via stdin, never argv, so it does not appear in `/proc/*/cmdline`.
- Token files are mode `600` on both machines. The `Server` header carries no version numbers. Tokens are never written to logs.
- The remote client validates responses (PNG magic bytes, atomic rename), so an interrupted transfer never leaves a partial file at a valid-looking path.

## What it deliberately does not guarantee

While the bridge is up, **any process running as your user on the remote machine** can read the token file and fetch whatever image is on your Mac clipboard at that moment. The token authenticates the machine pairing, not you personally. There is no way around this on the remote side: the client script needs the token to work.

## Where to run it

- **Personal server you fully control** — fine with the default `always` mode.
- **Shared machine (other human users)** — not recommended. Loopback traffic and process lists are more observable, and the value of a live clipboard feed to a hostile co-tenant is high.
- **Ephemeral cloud sandboxes / machines running untrusted agents** — use `armed` mode or don't install the Mac-side trust at all.

## Armed mode

```sh
# on the Mac: ~/.config/tmux-image-paste/config
IMAGEPASTE_MODE=armed
```

The server then answers `409 not armed` until you explicitly run `imagepaste-server arm [seconds]` on the Mac, and serves **exactly one successful image transfer** per arm (a "no image" miss does not consume it). The exposure window shrinks from "whenever the tunnel is up" to "the few seconds after you decided to paste".

## Reporting

Open a GitHub issue for anything non-sensitive. For vulnerabilities, use GitHub's private security advisory on this repository.
