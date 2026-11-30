#!/usr/bin/env bash
set -euo pipefail

attempt=1
while (( attempt <= 2 )); do
  log="artifacts/android-diagnostics/performance-smoke-attempt-${attempt}.log"
  echo "Running emulator integration smoke (attempt ${attempt}/2)."
  if timeout --signal=TERM --kill-after=10s 10m flutter test integration_test/performance_smoke_test.dart -d emulator-5554 >"$log" 2>&1; then
    cat "$log"
    exit 0
  else
    status=$?
  fi
  cat "$log"

  # Retry only recognized pre-test transport/startup failures. A failed
  # assertion, compilation error, or missing dependency/artifact is final.
  if grep -Eiq 'Expected:|Actual:|Some tests failed|TestFailure|Failed assertion|Unresolved reference|Compilation failed|Could not find|No matching variant|not found:|e: .*\.kt(:[0-9]+)*|\.dart:[0-9]+:[0-9]+: Error:|Execution failed for task.*(compile|kapt|ksp)' "$log"; then
    echo "Failure is an assertion, compiler, or missing-artifact error; not retrying." >&2
    exit "$status"
  fi
  if (( attempt >= 2 )) || ! grep -Eiq 'Failed to start Dart Development Service|Dart Development Service.*(failed|error)|device offline|device not found|no devices/emulators found|Connection reset by peer|Connection timed out|Connection refused|Read timed out|Connect timed out|SocketTimeoutException|UnknownHostException|Temporary failure in name resolution|Could not GET .* (502|503|504)|Received status code (502|503|504)' "$log"; then
    echo "Failure did not match a retryable transient startup/transport signature, or retry budget was exhausted." >&2
    exit "$status"
  fi

  echo "Confirmed transient emulator/transport startup failure; retrying once after 10 seconds." >&2
  sleep 10
  attempt=$((attempt + 1))
done
exit 1
