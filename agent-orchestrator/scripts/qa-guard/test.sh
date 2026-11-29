#!/bin/sh
set -eu
for name in $(env | sed -n 's/^\(DISPATCH_QA_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$name"; done
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir "$tmp/bin"
printf '#!/bin/sh\nprintf "forwarded\\n"\n' > "$tmp/bin/agent-device"
cat > "$tmp/bin/adb" <<'EOF'
#!/bin/sh
if [ "${1-}" = devices ]; then
  printf 'List of devices attached\nphysical123\tdevice\nemulator-5554\tdevice\n'
else
  printf 'forwarded\n'
fi
EOF
chmod +x "$tmp/bin/"*
PATH="$dir/bin:$tmp/bin:$PATH"; export PATH
allow() { "$@" >/dev/null || { echo "FAIL allow: $*" >&2; exit 1; }; }
deny() {
  rc=0
  "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
  [ "$rc" -eq 3 ] && grep -q '^QA_GUARD: ' "$tmp/err" || { echo "FAIL deny: $* (exit $rc)" >&2; exit 1; }
}
# Match dispatch's controlled non-login zsh startup, even with a hostile inherited PATH.
qa_path="$dir/bin:$tmp/bin:$PATH"
resolved=$(env PATH="$tmp/bin:$PATH" DISPATCH_QA_PATH="$qa_path" ZDOTDIR="$dir" /bin/zsh -c 'command -v agent-device; command -v adb')
[ "$resolved" = "$(printf '%s\n%s' "$dir/bin/agent-device" "$dir/bin/adb")" ] || { echo "FAIL guard PATH: $resolved" >&2; exit 1; }
allow agent-device open Timeshel
allow agent-device open --timeout 3000 --udid simulator Timeshel
deny agent-device install file.apk
deny agent-device launch unknown
deny agent-device open --provider-project Timeshel unknown
grep -q 'ambiguous option' "$tmp/err"
allow agent-device open --foreground Timeshel
deny agent-device --device physical123 snapshot
deny agent-device --udid=physical123 open Timeshel
DISPATCH_QA_DEVICES=physical123; export DISPATCH_QA_DEVICES
deny agent-device --device physical123 snapshot
unset DISPATCH_QA_DEVICES
allow agent-device --platform android --serial emulator-5554 open Timeshel
deny agent-device --platform android --serial physical open Timeshel
deny agent-device --serial physical open Timeshel
DISPATCH_QA_DEVICES=phone; export DISPATCH_QA_DEVICES
allow agent-device --device phone snapshot
allow agent-device --platform android --device phone snapshot
deny agent-device --platform android --device ABCD1234 snapshot
allow agent-device --udid phone open --timeout 3000 Timeshel
deny agent-device open Timeshel
deny agent-device --session saved snapshot
DISPATCH_QA_DEVICES=physical; export DISPATCH_QA_DEVICES
deny agent-device --serial physical open Timeshel
DISPATCH_QA_DEVICES=phone; export DISPATCH_QA_DEVICES
deny agent-device --device other snapshot
unset DISPATCH_QA_DEVICES
allow adb devices
allow adb -H localhost -P 5037 -s emulator-5554 shell ls
allow adb -s emulator-5554 shell ls
deny adb shell ls
deny adb -s physical shell ls
deny adb -s physical shell echo -s emulator-5554
ANDROID_SERIAL=emulator-5554; export ANDROID_SERIAL
allow adb shell ls
deny adb -s physical shell ls
# Exercise the actual dispatch length check with representative QA launch arguments.
dispatch="$dir/../dispatch.sh"
# Exercise the actual wrapper construction and herdr environment with a fake codex.
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$tmp/bin/codex"
chmod +x "$tmp/bin/codex"
sed -n '/^    qa_path=/,/^    chmod 555 /p' "$dispatch" > "$tmp/wrapper.zsh"
sed -n '/^      \[\[ \$mode == qa \]\] && tab_env+=/p' "$dispatch" >> "$tmp/wrapper-env.zsh"
cat >> "$tmp/wrapper.zsh" <<'EOF'
scratch=$TEST_SCRATCH mode=qa
tab_env=(--env "TMPDIR=$scratch")
source "$TEST_ENV_FILE"
[[ $qa_wrapper == /* && $qa_wrapper != $scratch/* && $qa_wrapper_dir != $scratch && $qa_wrapper_dir != $TMPDIR/* ]] || exit 1
[[ $(stat -f %Lp "$qa_wrapper") == 555 && $(stat -f %Lp "$qa_wrapper_dir") == 555 ]] || exit 1
for entry in "${tab_env[@]}"; do
  [[ $entry != PATH=* || $entry != *$scratch* ]] || exit 1
done
result=$(env "${(@)tab_env:#--env}" /bin/zsh -c 'codex marker')
[[ $result == *allow_login_shell=false* && $result == *features.shell_snapshot=false* && $result == *marker* ]] || exit 1
chmod u+w "$qa_wrapper_dir"
rm -rf "$qa_wrapper_dir"
EOF
mkdir "$tmp/scratch"
TEST_SCRATCH="$tmp/scratch" TEST_ENV_FILE="$tmp/wrapper-env.zsh" skill_dir="$(dirname "$(dirname "$dir")")" TMPDIR="$tmp/scratch" /bin/zsh "$tmp/wrapper.zsh" || { echo 'FAIL herdr QA wrapper' >&2; exit 1; }
sed -n '/^herdr_pane_input_fits() {/,/^find_run_transcript() {/p' "$dispatch" | sed '$d' > "$tmp/length.zsh"
cat >> "$tmp/length.zsh" <<'EOF'
model=gpt-6.1-terra effort=high mode=qa
mcp_args=(-c 'mcp_servers.example.enabled=false')
qa_flags=(-c sandbox_workspace_write.network_access=true)
scratch_args=(--add-dir /tmp/example/runs/qa.tmp)
EOF
sed -n '/^    margs=(-m "\$model"/p; /margs+=("${mcp_args\[@\]}")/p; /margs+=(-s workspace-write/p' "$dispatch" >> "$tmp/length.zsh"
cat >> "$tmp/length.zsh" <<'EOF'
herdr_agent_start_fits codex "${margs[@]}"
! herdr_pane_input_fits "${(l:1011::x:)}"
EOF
/bin/zsh "$tmp/length.zsh" || { echo 'FAIL herdr QA input length' >&2; exit 1; }
echo 'qa-guard tests: PASS'
