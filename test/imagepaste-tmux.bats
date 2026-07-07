#!/usr/bin/env bats
# Client tests: stub curl via PATH, run imagepaste-tmux outside tmux so
# outcomes surface as exit codes and stderr.

setup() {
    REPO="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
    WORK="$(mktemp -d)"
    export IMAGEPASTE_CONFIG_DIR="$WORK/config"
    export IMAGEPASTE_LOG_FILE="$WORK/log"
    mkdir -p "$IMAGEPASTE_CONFIG_DIR"
    echo "test-token" > "$IMAGEPASTE_CONFIG_DIR/token"
    chmod 600 "$IMAGEPASTE_CONFIG_DIR/token"
    echo "IMAGEPASTE_SAVE_DIR=$WORK/saved" > "$IMAGEPASTE_CONFIG_DIR/config"
    mkdir -p "$WORK/stub"
    export PATH="$WORK/stub:$PATH"
    unset TMUX TMUX_PANE
}

teardown() { rm -rf "$WORK"; }

# stub_curl STATUS [BODY_MODE]: fake curl that honours -o FILE and -w,
# writing a valid PNG (png), garbage (junk), or nothing (empty)
stub_curl() {
    cat > "$WORK/stub/curl" <<EOF
#!/bin/sh
out=""
prev=""
for a in "\$@"; do
    [ "\$prev" = "-o" ] && out="\$a"
    prev="\$a"
done
case "$2" in
    png)  printf '\211PNG\r\n\032\nbody' > "\$out" ;;
    junk) printf 'not a png' > "\$out" ;;
esac
printf '%s' "$1"
EOF
    chmod +x "$WORK/stub/curl"
}

@test "200 with valid png saves file and prints path" {
    stub_curl 200 png
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 0 ]
    [ -f "$output" ]
    head -c 8 "$output" | od -An -tx1 | tr -d ' \n' | grep -q '^89504e470d0a1a0a$'
}

@test "404 reports no image and saves nothing" {
    stub_curl 404 empty
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no image"* ]]
    [ -z "$(ls "$WORK/saved" 2>/dev/null)" ]
}

@test "403 reports bad token" {
    stub_curl 403 empty
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 1 ]
    [[ "$output" == *"bad token"* ]]
}

@test "409 reports not armed" {
    stub_curl 409 empty
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not armed"* ]]
}

@test "500 reports Mac server error" {
    stub_curl 500 empty
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 1 ]
    [[ "$output" == *"server error"* ]]
}

@test "200 with invalid body is rejected, no partial file kept" {
    stub_curl 200 junk
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not a valid PNG"* ]]
    [ -z "$(ls "$WORK/saved" 2>/dev/null)" ]
}

@test "token never appears in curl argv" {
    cat > "$WORK/stub/curl" <<'EOF'
#!/bin/sh
for a in "$@"; do
    case "$a" in *test-token*) echo "LEAK" >&2; exit 99 ;; esac
done
out=""
prev=""
for a in "$@"; do
    [ "$prev" = "-o" ] && out="$a"
    prev="$a"
done
printf '\211PNG\r\n\032\nbody' > "$out"
printf '200'
EOF
    chmod +x "$WORK/stub/curl"
    run "$REPO/bin/imagepaste-tmux"
    [ "$status" -eq 0 ]
}

@test "outcomes are logged" {
    stub_curl 404 empty
    run "$REPO/bin/imagepaste-tmux"
    grep -q 'outcome=fail reason="no image' "$IMAGEPASTE_LOG_FILE"
}
