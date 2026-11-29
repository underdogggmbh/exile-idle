extends SceneTree
## Shared runner for the headless tests. A test file extends this file and puts its checks in _run(),
## which ends with "return true". A runtime error stops _run() early: that counts as a failure
## instead of hanging the run, and the exit code is the number of failed checks.
## Run every suite with tests/run_all.sh.

var failures := 0


func _initialize() -> void:
	var finished: Variant = call("_run")
	if finished != true:
		failures += 1
		print("  FAIL the test stopped early. Look for SCRIPT ERROR above.")
	print("\n%s: %d failed checks" % ["FAIL" if failures else "OK", failures])
	quit(failures)


func _run() -> bool:
	return true


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool
	if got is float or expected is float:
		same = got != null and expected != null and is_equal_approx(float(got), float(expected))
	else:
		same = typeof(got) == typeof(expected) and got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
