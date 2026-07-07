<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>dev.tmux-image-paste.server</string>
    <key>ProgramArguments</key>
    <array>
        <string>@@BIN@@/imagepaste-server</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>@@HOME@@/Library/Logs/tmux-image-paste-server.log</string>
    <key>StandardErrorPath</key>
    <string>@@HOME@@/Library/Logs/tmux-image-paste-server.log</string>
</dict>
</plist>
