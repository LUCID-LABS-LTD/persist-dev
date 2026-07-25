#!/usr/bin/env bash
# connect.sh — Zero-friction client connection script for persist-dev.
# Connects your laptop/phone to your persist-dev server over mosh (or SSH fallback).
#
# Usage:
#   ./connect.sh [SERVER_IP] [PROJECT_NAME]
#   curl -fsSL https://.../connect.sh | bash -s -- [SERVER_IP] [PROJECT_NAME]
#
# Examples:
#   ./connect.sh 100.123.45.67            # Connect to server menu & save IP
#   ./connect.sh 100.123.45.67 my-project # Attach straight to a project
#   ./connect.sh                          # Reconnect to saved server IP
#   ./connect.sh --install                # Install `connect` command to ~/.local/bin
#
# Options:
#   -p, --port PORT     Custom SSH port (default: 2222)
#   --ssh-only          Force plain SSH instead of mosh
#   --loop, -l          Auto-prompt to reconnect if session disconnects
#   --install           Install `connect` shortcut to ~/.local/bin
#   -h, --help          Show this help message
set -euo pipefail

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/persist-dev"
CONFIG_FILE="$CONFIG_DIR/client.conf"
PORT_SSH="2222"
SSH_ONLY=false
LOOP_MODE=false
SERVER_IP=""
PROJECT_NAME=""

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  BOLD=$'\033[1m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'; CYAN=$'\033[0;36m'; RED=$'\033[0;31m'; RESET=$'\033[0m'
else
  BOLD=''; GREEN=''; YELLOW=''; CYAN=''; RED=''; RESET=''
fi

load_saved_ip() {
  if [ -f "$CONFIG_FILE" ]; then
    SERVER_IP="$(cat "$CONFIG_FILE" 2>/dev/null | tr -d '\r\n' | xargs)"
  fi
}

save_ip() {
  local ip="$1"
  mkdir -p "$CONFIG_DIR"
  echo "$ip" > "$CONFIG_FILE"
}

show_help() {
  cat <<EOF
${BOLD}persist-dev client connector${RESET}

Usage:
  connect.sh [SERVER_IP] [PROJECT_NAME] [options]

Examples:
  ./connect.sh 100.123.45.67            Connect to server menu (saves IP)
  ./connect.sh 100.123.45.67 my-proj    Connect directly to project
  ./connect.sh                          Connect to last saved server
  ./connect.sh --install                Install 'connect' to ~/.local/bin

Options:
  -p, --port PORT       Host SSH port (default: 2222)
  --ssh-only            Force plain SSH connection instead of mosh
  --loop, -l            Auto-prompt to reconnect when disconnected
  --install             Install 'connect' script to ~/.local/bin
  -h, --help            Show this help text
EOF
}

install_shortcut() {
  local target_dir="$HOME/.local/bin"
  mkdir -p "$target_dir"
  local target_file="$target_dir/connect"
  local script_src="${BASH_SOURCE[0]}"
  if [ -f "$script_src" ]; then
    cp "$script_src" "$target_file"
    chmod +x "$target_file"
    echo -e "${GREEN}[persist-dev] Installed 'connect' command to $target_file${RESET}"
    if [[ ":$PATH:" != *":$target_dir:"* ]]; then
      echo -e "${YELLOW}Note: Add $target_dir to your PATH to run 'connect' from anywhere:${RESET}"
      echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
    fi
  else
    echo -e "${RED}[persist-dev] Cannot locate script source to install.${RESET}" >&2
    exit 1
  fi
}
run_connect() {
  local positionals=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--port)
        PORT_SSH="${2:-}"
        [ -z "$PORT_SSH" ] && { echo "[persist-dev] -p/--port requires a port number" >&2; exit 1; }
        shift 2
        ;;
      -p*)
        PORT_SSH="${1#-p}"
        shift
        ;;
      --port=*)
        PORT_SSH="${1#*=}"
        shift
        ;;
      --ssh-only)
        SSH_ONLY=true
        shift
        ;;
      --loop|-l)
        LOOP_MODE=true
        shift
        ;;
      --install)
        install_shortcut
        exit 0
        ;;
      -h|--help)
        show_help
        exit 0
        ;;
      -*)
        echo "[persist-dev] unknown option: $1" >&2
        show_help
        exit 1
        ;;
      *)
        positionals+=("$1")
        shift
        ;;
    esac
  done

  if [ "${#positionals[@]}" -ge 1 ]; then
    SERVER_IP="${positionals[0]}"
  fi
  if [ "${#positionals[@]}" -ge 2 ]; then
    PROJECT_NAME="${positionals[1]}"
  fi

  if [ -z "$SERVER_IP" ]; then
    load_saved_ip
  fi

  if [ -z "$SERVER_IP" ]; then
    if [ -t 0 ]; then
      echo -e "${BOLD}${CYAN}=== persist-dev Client Connection ===${RESET}"
      read -r -p "Enter server Tailscale IP or address: " SERVER_IP
      SERVER_IP="$(echo "$SERVER_IP" | tr -d '\r\n' | xargs)"
    fi
  fi

  if [ -z "$SERVER_IP" ]; then
    echo -e "${RED}[persist-dev] Error: Server IP or hostname required.${RESET}" >&2
    echo "Usage: connect.sh <SERVER_IP> [PROJECT_NAME]" >&2
    exit 1
  fi

  save_ip "$SERVER_IP"

  if [ -n "$PROJECT_NAME" ]; then
    DEV_CMD="dev attach $PROJECT_NAME"
  else
    DEV_CMD="dev menu"
  fi

  if [ "$LOOP_MODE" = "true" ]; then
    while true; do
      do_connect
      if [ -t 0 ]; then
        read -r -p "[persist-dev] Disconnected. Reconnect to $SERVER_IP? [Y/n] " ans || true
        if [[ "$ans" =~ ^[Nn]$ ]]; then
          echo "[persist-dev] Exited."
          break
        fi
      else
        break
      fi
    done
  else
    do_connect
  fi
}

do_connect() {
  echo -e "${BOLD}${CYAN}[persist-dev] Connecting to $SERVER_IP (SSH port $PORT_SSH)...${RESET}"
  if [ "$SSH_ONLY" = "false" ] && command -v mosh >/dev/null 2>&1; then
    mosh --ssh="ssh -p $PORT_SSH" "dev@$SERVER_IP" -- $DEV_CMD || true
  else
    if [ "$SSH_ONLY" = "false" ]; then
      echo -e "${YELLOW}[persist-dev] mosh client not found; using SSH fallback.${RESET}" >&2
      echo -e "${YELLOW}Tip: Install mosh (brew install mosh / apt install mosh) for IP roaming & instant reconnects.${RESET}" >&2
    fi
    ssh -t -p "$PORT_SSH" "dev@$SERVER_IP" -- $DEV_CMD || true
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  run_connect "$@"
fi
