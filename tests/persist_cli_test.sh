#!/usr/bin/env bash
# Unit tests for persist client CLI connector script.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERSIST_SCRIPT="$SCRIPT_DIR/../persist"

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
check "persist syntax check" 0 bash -n "$PERSIST_SCRIPT"

# 2. Test --help
help_out=$(bash "$PERSIST_SCRIPT" --help)
check "persist --help output" 0 grep -q "persist-dev CLI Client Connector" <<< "$help_out"

# 3. Test missing IP error in non-interactive environment
tmp_conf_dir="$(mktemp -d)"
missing_out=$(XDG_CONFIG_HOME="$tmp_conf_dir" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" </dev/null 2>&1 || true)
check "persist missing IP error message" 0 grep -q "Server IP or hostname required" <<< "$missing_out"

# 4. Test persist connect <IP> saving & connection
tmp_conf_dir2="$(mktemp -d)"
connect_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" connect 100.200.30.40 --ssh-only 2>&1 || true)
check "persist connect saves IP" 0 [ -f "$tmp_conf_dir2/persist-dev/client.conf" ]
saved_ip=$(cat "$tmp_conf_dir2/persist-dev/client.conf" 2>/dev/null | tr -d '\r\n')
check "persist connect saved correct IP" 0 [ "$saved_ip" = "100.200.30.40" ]

# 5. Test subcommand dispatch with saved IP (e.g. persist attach my-proj)
attach_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" attach my-proj 2>&1 || true)
check "persist attach uses saved IP and target" 0 grep -q "dev attach my-proj" <<< "$attach_out"

# 6. Test direct project attach by name (e.g. persist my-proj)
direct_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" my-proj 2>&1 || true)
check "persist <project> target" 0 grep -q "dev attach my-proj" <<< "$direct_out"

# 7. Test persist ls
ls_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" ls 2>&1 || true)
check "persist ls target" 0 grep -q "dev ls" <<< "$ls_out"

# 8. Test persist doctor
doc_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" doctor 2>&1 || true)
check "persist doctor target" 0 grep -q "dev doctor" <<< "$doc_out"

# 9. Test persist stop, rm, run, rename
stop_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" stop my-proj 2>&1 || true)
check "persist stop target" 0 grep -q "dev stop my-proj" <<< "$stop_out"

rm_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" rm my-proj 2>&1 || true)
check "persist rm target" 0 grep -q "dev rm my-proj" <<< "$rm_out"

run_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" run my-proj codex 2>&1 || true)
check "persist run target" 0 grep -q "dev run my-proj codex" <<< "$run_out"

rename_out=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" rename old-proj new-proj 2>&1 || true)
check "persist rename target" 0 grep -q "dev rename old-proj new-proj" <<< "$rename_out"

# 9. Test persist --install
tmp_home="$(mktemp -d)"
HOME="$tmp_home" bash "$PERSIST_SCRIPT" --install >/dev/null 2>&1 || true
check "persist --install creates binary" 0 [ -x "$tmp_home/.local/bin/persist" ]

# 10. Test non-interactive commands bypass mosh (mosh teardown erases output)
ls_route=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" ls 2>&1 || true)
check "persist ls uses ssh not mosh" 0 bash -c "grep -q 'SSH ARGS' <<< '$ls_route' && ! grep -q 'MOSH ARGS' <<< '$ls_route'"
attach_route=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" attach my-proj 2>&1 || true)
check "persist attach still uses mosh" 0 grep -q "MOSH ARGS" <<< "$attach_route"
ctx_route=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" ctx show notes 2>&1 || true)
check "persist ctx show uses ssh not mosh" 0 bash -c "grep -q 'SSH ARGS' <<< '$ctx_route' && ! grep -q 'MOSH ARGS' <<< '$ctx_route'"
upd_route=$(XDG_CONFIG_HOME="$tmp_conf_dir2" PATH="$tmp_bin:$PATH" bash "$PERSIST_SCRIPT" update 2>&1 || true)
check "persist update routes to dev update over ssh" 0 bash -c "grep -q 'dev update' <<< '$upd_route' && ! grep -q 'MOSH ARGS' <<< '$upd_route'"
# Cleanup
rm -rf "$tmp_conf_dir" "$tmp_conf_dir2" "$tmp_bin" "$tmp_home"

if [ "$fail" -ne 0 ]; then
  echo "$fail test(s) failed"
  exit 1
fi
echo "all persist CLI tests passed"

