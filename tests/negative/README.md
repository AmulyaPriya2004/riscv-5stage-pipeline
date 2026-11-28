# Negative tests

Programs that **must fail**. They check the test flow itself: if one of them
passes, the testbench or `scripts/run_tests.py` would accept a broken result.
`make negative` runs them with `run_tests.py --expect-fail`.

| Program | Why it must fail |
|---------|------------------|
| `fake_pass` | prints a line starting with `PASS`, then returns 1 (its printed output is exactly as expected, so only the real result can make it fail) |
| `wrong_output` | returns 0, but prints a different text than `wrong_output.expected` |
| `extra_output` | returns 0 and prints the expected lines, plus one extra line |
| `tohost_byte` | ends with `sb` to TOHOST instead of `sw` (only 1 of 4 bytes written) |
| `timeout` | never ends (run with a small `+MAX_CYCLES`) |
