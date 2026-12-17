#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
[[ "$EUID" -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
[[ -s "$ROOT_DIR/menu.sh" ]] || { echo "menu.sh missing." >&2; exit 1; }
install -o root -g root -m 0755 "$ROOT_DIR/menu.sh" /usr/local/bin/bumiayuvpn-menu
cat > /usr/local/bin/menu <<'EOF'
#!/usr/bin/env bash
exec /usr/local/bin/bumiayuvpn-menu "$@"
EOF
chmod 0755 /usr/local/bin/menu
echo "BUMIAYUVPN menu installed. Run: menu"
