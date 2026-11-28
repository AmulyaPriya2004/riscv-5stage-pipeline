# Negative tests

Programs that **must fail**. They check the test flow itself: if one of them
passes, the testbench or `scripts/run_tests.py` would accept a broken result.
`make negative` runs them with `run_tests.py --expect-fail`.

Each program has a `<name>.reason` file with the text its FAIL line must
contain. A run only counts as "failed as expected" if the simulator really ran
(normal exit, exactly one result line) and failed for that reason, so a broken
simulator or a failure for some other reason is reported.

`make negative` also runs a testbench self-test: `simple.hex` with
`+SELFTEST_BE_X`, which forces an unknown (X) byte enable on the TOHOST store.

| Program | Why it must fail | Reason (`.reason`) |
|---------|------------------|--------------------|
| `fake_pass` | prints a line starting with `PASS`, then returns 1 (its printed output is exactly as expected, so only the real result can make it fail) | `check 1 failed` |
| `wrong_output` | returns 0, but prints a different text than `wrong_output.expected` | `console output differs` |
| `extra_output` | returns 0 and prints the expected lines, plus one extra line | `console output differs` |
| `tohost_byte` | ends with `sb` to TOHOST instead of `sw` (only 1 of 4 bytes written) | `TOHOST was not written with sw` |
| `timeout` | never ends (run with a small `+MAX_CYCLES`) | `timeout after` |
