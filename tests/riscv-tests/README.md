# riscv-tests (rv32ui)

The `hex/` files here are built from the official
[riscv-tests](https://github.com/riscv-software-src/riscv-tests) suite, `isa/rv32ui`
(commit `eeacd55`), with our own `env/riscv_test.h` instead of the standard
`env/p` one, because this core has no CSRs, traps or `ecall`.

- 38 of the 39 rv32ui tests are used. `fence_i` is left out because it needs
  self-modifying code, which separate instruction and data memories cannot do.
- `<name>.hex` is the code, `<name>.data.hex` the initial data memory (only for
  tests that have a `.data` section).
- Pass/fail is reported by a store to `0xFFC`, like our own tests.

The riscv-tests are BSD licensed, see `LICENSE` in this folder.

To rebuild them (needs a RISC-V GCC):

```sh
git clone https://github.com/riscv-software-src/riscv-tests
make compliance-hex RISCV_TESTS=riscv-tests
```
