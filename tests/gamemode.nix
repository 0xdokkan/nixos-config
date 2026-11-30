{ pkgs }:

let
  script = ../dotfiles/mango/scripts/gamemode.sh;
  # Never use the compositor or the notification bus of the host machine.
  mmsgStub = pkgs.writeShellScriptBin "mmsg" ''
    set -eu
    test "$#" -eq 2
    test "$1" = dispatch
    case $2 in
      load_config_file,*) ;;
      *) exit 3 ;;
    esac
    printf '%s\n' "''${2#load_config_file,}" >> "$TEST_MMSG_CALLS"
    if [ "''${TEST_MMSG_DELAY:-0}" = 1 ]; then
      sleep 0.1
    fi
    case ''${TEST_MMSG_FAIL:-0} in
      0) echo '{"success":true}' ;;
      exit) exit 42 ;;
      *) echo '{"error":"unknown function"}' ;;
    esac
  '';
  notifyStub = pkgs.writeShellScriptBin "notify-send" ''
    printf '%s\n' "$@" >> "$TEST_NOTIFICATIONS"
    test "''${TEST_NOTIFY_FAIL:-0}" = 0
  '';
in
pkgs.runCommand "mango-gamemode-checked" {
  nativeBuildInputs = [ pkgs.bash pkgs.coreutils pkgs.util-linux pkgs.gnugrep mmsgStub notifyStub ];
} ''
  set -eu
  testRoot="$TMPDIR/gamemode tests"
  export XDG_CONFIG_HOME="$testRoot/config files"
  export XDG_RUNTIME_DIR="$testRoot/runtime"
  export MANGO_INSTANCE_SIGNATURE="$XDG_RUNTIME_DIR/mango-session 1.sock"
  export TEST_MMSG_CALLS="$testRoot/mmsg calls"
  export TEST_NOTIFICATIONS="$testRoot/notifications"
  mkdir -p "$XDG_CONFIG_HOME/mango" "$XDG_RUNTIME_DIR"
  touch "$TEST_MMSG_CALLS" "$TEST_NOTIFICATIONS"
  touch "$XDG_CONFIG_HOME/mango/config.conf" "$XDG_CONFIG_HOME/mango/gaming.conf"

  run_toggle() {
    bash ${script}
  }
  state_file() {
    local sessionId
    sessionId=$(printf '%s' "$MANGO_INSTANCE_SIGNATURE" | sha256sum | cut -d ' ' -f 1)
    printf '%s/mango-gamemode/%s.state\n' "$XDG_RUNTIME_DIR" "$sessionId"
  }
  assert_state() {
    test "$(cat "$(state_file)")" = "$1"
  }
  assert_target() {
    test "$(tail -n 1 "$TEST_MMSG_CALLS")" = "$XDG_CONFIG_HOME/mango/$1"
  }

  # ON then OFF; every path contains spaces to check that the
  # arguments stay whole.
  run_toggle
  assert_state gaming
  assert_target gaming.conf
  grep -q '^ON ' "$TEST_NOTIFICATIONS"
  run_toggle
  assert_state normal
  assert_target config.conf
  grep -q '^OFF ' "$TEST_NOTIFICATIONS"

  # A new mango instance in the same runtime: it must start from normal,
  # without overwriting the state of the first instance, still in gaming.
  run_toggle
  assert_state gaming
  firstSocket="$MANGO_INSTANCE_SIGNATURE"
  firstState=$(state_file)
  export MANGO_INSTANCE_SIGNATURE="$XDG_RUNTIME_DIR/mango-session 2.sock"
  run_toggle
  assert_state gaming
  assert_target gaming.conf
  test "$(cat "$firstState")" = gaming
  run_toggle
  assert_state normal
  export MANGO_INSTANCE_SIGNATURE="$firstSocket"
  run_toggle
  assert_state normal
  assert_target config.conf

  # mmsg exits with an error, or mango answers {"error":...} (mmsg still
  # exits with 0): the state stays, the next toggle retries the same
  # switch instead of pretending that the failed one succeeded.
  for failure in exit reply; do
    export TEST_MMSG_FAIL=$failure
    if run_toggle > "$testRoot/error" 2>&1; then
      echo "A mango error ($failure) was ignored" >&2
      exit 1
    fi
    assert_state normal
    grep -q 'previous state kept' "$testRoot/error"
    unset TEST_MMSG_FAIL
  done
  run_toggle
  assert_state gaming
  export TEST_MMSG_FAIL=reply
  if run_toggle > "$testRoot/error" 2>&1; then
    exit 1
  fi
  assert_state gaming
  unset TEST_MMSG_FAIL
  run_toggle
  assert_state normal

  # The switch still succeeds even if the notification service is absent.
  export TEST_NOTIFY_FAIL=1
  run_toggle
  assert_state gaming
  unset TEST_NOTIFY_FAIL
  run_toggle
  assert_state normal

  # Environment not available: explicit error, no IPC attempt.
  callsBefore=$(wc -l < "$TEST_MMSG_CALLS")
  if (unset MANGO_INSTANCE_SIGNATURE; run_toggle) > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'needs XDG_RUNTIME_DIR and MANGO_INSTANCE_SIGNATURE' "$testRoot/error"
  if (unset XDG_RUNTIME_DIR; run_toggle) > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'needs XDG_RUNTIME_DIR and MANGO_INSTANCE_SIGNATURE' "$testRoot/error"
  if (export XDG_RUNTIME_DIR="$testRoot/absent"; run_toggle) > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'is not a writable directory' "$testRoot/error"

  # Without gaming.conf mango would start again from its defaults (no
  # binds): better to send it nothing. Same with a comma in the path,
  # which mango would use to split the arguments.
  mv "$XDG_CONFIG_HOME/mango/gaming.conf" "$testRoot/gaming.conf"
  if run_toggle > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'config not usable' "$testRoot/error"
  assert_state normal
  mv "$testRoot/gaming.conf" "$XDG_CONFIG_HOME/mango/gaming.conf"
  if (export XDG_CONFIG_HOME="$testRoot/a,b"; mkdir -p "$XDG_CONFIG_HOME/mango"
      touch "$XDG_CONFIG_HOME/mango/gaming.conf"; run_toggle) > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'config not usable' "$testRoot/error"
  test "$(wc -l < "$TEST_MMSG_CALLS")" -eq "$callsBefore"

  # An unexpected state is no licence to flip the mode blindly.
  printf 'broken\n' > "$(state_file)"
  if run_toggle > "$testRoot/error" 2>&1; then
    exit 1
  fi
  grep -q 'invalid state' "$testRoot/error"
  test "$(wc -l < "$TEST_MMSG_CALLS")" -eq "$callsBefore"

  # Two concurrent toggles are serialised and end up back in normal.
  export MANGO_INSTANCE_SIGNATURE="$XDG_RUNTIME_DIR/mango.concurrent.sock"
  export TEST_MMSG_DELAY=1
  run_toggle &
  firstPid=$!
  run_toggle &
  secondPid=$!
  wait "$firstPid"
  wait "$secondPid"
  assert_state normal
  assert_target config.conf
  test "$(wc -l < "$TEST_MMSG_CALLS")" -eq "$((callsBefore + 2))"

  echo 'gamemode: on/off, sessions, mango errors, missing config and concurrency verified'
  touch "$out"
''
