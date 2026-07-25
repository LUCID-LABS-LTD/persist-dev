#!/usr/bin/env bash
# Unit tests for connect.sh client connector script.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONNECT_SCRIPT="$SCRIPT_DIR/../connect.sh"

fail=0
check() {
  local desc="$1" expected="$2"; shift 2
  if "$@"; then got=0; else got=1; fi
  if [ "$got" -eq "$expected" ]; then
    echo "PASS: $desc"
  else
    echo "FAIL: $desc"
    fail=$((fail + 1))
  fi
}

# Setup temp bin dir with mock ssh and mosh
tmp_bin="$(mktemp -d)"
cat <<'EOF' > "$tmp_bin/mosh"
#!/bin/sh
echo "MOSH ARGS: $*"
EOF
cat <<'EOF' > "$tmp_bin/ssh"
#!/bin/sh
echo "SSH ARGS: $*"
EOF
chmod +x "$tmp_bin/mosh" "$tmp_bin/ssh"

# 1. Test syntax
check "connect.sh syntax check" 0 bash -n "$CONNECT_SCRIPT"

# 2. Test --help
help_out=$(bash "$CONNECT_SCRIPT" --help)
check "connect.sh --help output" 0 grep -q "persist-dev client connector" <<< "$help_out"

# 3. Test missing IP error in non-interactive environment
tmp_conf_dir="$(mktemp -d)"
missing_out=$(XDG_CONFIG_HOME="$tmp_conf_dir" PATH="$tmp_bin:$PATH" bash "$CONNECT_SCRIPT" </dev/null 2>&1 || true)
check "connect.sh missing IP error message" 0 grep -q "Server IP or hostname required" <<< "$missing_out"

# 4. Test IP persistence & saving
tmp_conf_dir2="$(mktemp -d)"
save_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$CONNECT_SCRIPT" 100.200.10.20 my-test-proj --ssh-only 2>&1 || true)

check "connect.sh saves IP to config" 0 [ -f "$tmp_conf_dir2/persist-dev/client.conf" ]
saved_ip=$(cat "$tmp_conf_dir2/persist-dev/client.conf" 2>/dev/null | tr -d '\r\n')
check "connect.sh saved correct IP" 0 [ "$saved_ip" = "100.200.10.20" ]

# 5. Test loading saved IP when CLI IP argument is omitted
reuse_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$CONNECT_SCRIPT" --ssh-only 2>&1 || true)
check "connect.sh reuses saved IP" 0 grep -q "100.200.10.20" <<< "$reuse_out"

# 6. Test mosh invocation & project target
mosh_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$CONNECT_SCRIPT" 100.200.10.20 my-test-proj 2>&1 || true)
check "connect.sh invokes mosh with attach project target" 0 grep -q "dev attach my-test-proj" <<< "$mosh_out"

# Cleanup
rm -rf "$tmp_conf_dir" "$tmp_conf_dir2" "$tmp_bin"

if [ "$fail" -ne 0 ]; then
  echo "$fail test(s) failed"
  exit 1
fi
echo "all connect.sh tests passed"
