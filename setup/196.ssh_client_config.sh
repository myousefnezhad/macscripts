
#!/usr/bin/env bash

set -euo pipefail

SSH_DIR="$HOME/.ssh"
SSH_CONFIG="$SSH_DIR/config"

BEGIN_MARKER="# BEGIN MANAGED SECURE SSH"
END_MARKER="# END MANAGED SECURE SSH"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

# Preferred hybrid post-quantum and classical algorithms
PREFERRED_KEX=(
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
    "curve25519-sha256"
)

PREFERRED_CIPHERS=(
    "aes256-gcm@openssh.com"
    "chacha20-poly1305@openssh.com"
)

# Select algorithms supported by local OpenSSH
filter_algorithms() {
    local category="$1"
    shift

    local supported
    local result=""
    local algorithm

    supported="$(ssh -Q "$category")"

    for algorithm in "$@"; do
        if grep -Fxq "$algorithm" <<< "$supported"; then
            result="${result:+$result,}$algorithm"
        else
            printf 'Skipping unsupported algorithm: %s\n' \
                "$algorithm" >&2
        fi
    done

    printf '%s' "$result"
}

KEX="$(filter_algorithms kex "${PREFERRED_KEX[@]}")"
CIPHERS="$(filter_algorithms cipher "${PREFERRED_CIPHERS[@]}")"

if [[ -z "$KEX" || -z "$CIPHERS" ]]; then
    echo "ERROR: No compatible algorithms found."
    exit 1
fi

# Create temporary configuration
TEMP_CONFIG="$(mktemp "$SSH_DIR/config.tmp.XXXXXX")"
trap 'rm -f "$TEMP_CONFIG"' EXIT

cat > "$TEMP_CONFIG" <<EOF
$BEGIN_MARKER
Host *
    KexAlgorithms $KEX
    Ciphers $CIPHERS
    PubkeyAuthentication yes
    ForwardAgent no
    HashKnownHosts yes
    StrictHostKeyChecking ask
$END_MARKER

EOF

# Preserve existing configuration without duplicating managed block
if [[ -f "$SSH_CONFIG" ]]; then
    awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
        $0 == begin { skip=1; next }
        $0 == end   { skip=0; next }
        !skip       { print }
    ' "$SSH_CONFIG" >> "$TEMP_CONFIG"
fi

chmod 600 "$TEMP_CONFIG"

# Validate configuration before installation
if ! ssh -F "$TEMP_CONFIG" -G localhost > /dev/null; then
    echo "ERROR: SSH configuration validation failed."
    exit 1
fi

# Backup existing configuration
if [[ -f "$SSH_CONFIG" ]]; then
    BACKUP="$(mktemp "$SSH_DIR/config.backup.XXXXXX")"
    cp -p "$SSH_CONFIG" "$BACKUP"
    chmod 600 "$BACKUP"
    echo "Backup created: $BACKUP"
fi

# Install validated configuration
mv "$TEMP_CONFIG" "$SSH_CONFIG"
chmod 600 "$SSH_CONFIG"

echo
echo "=============================================="
echo "Secure SSH configuration installed"
echo "=============================================="

ssh -V

echo
echo "Configuration: $SSH_CONFIG"
echo "Key exchange : $KEX"
echo "Ciphers      : $CIPHERS"

echo
if [[ "$KEX" == *mlkem* || "$KEX" == *sntrup* ]]; then
    echo "[OK] Hybrid post-quantum key exchange enabled."
else
    echo "[WARNING] Only classical key exchange available."
fi

echo "[OK] SSH configuration validated."
echo "=============================================="

