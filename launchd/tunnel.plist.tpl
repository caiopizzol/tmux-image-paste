<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>dev.tmux-image-paste.tunnel.@@HOST@@</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/ssh</string>
        <string>-N</string>
        <string>@@HOST@@-imagepaste</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ThrottleInterval</key>
    <integer>15</integer>
    <key>StandardOutPath</key>
    <string>@@HOME@@/Library/Logs/tmux-image-paste-tunnel-@@HOST@@.log</string>
    <key>StandardErrorPath</key>
    <string>@@HOME@@/Library/Logs/tmux-image-paste-tunnel-@@HOST@@.log</string>
</dict>
</plist>
