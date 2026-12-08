# Working in this repository

Notes for automated contributors. `README.md` covers what the suite is and
how to run it; this file is about the conventions a change has to keep.

## Before changing a test, read its header

Every test opens with a comment stating the rule it checks and why the cases
are the way they are. That comment is the specification for the file. If a
change makes it wrong, the comment is part of the change.

## Adding a test

1. `test-<subject>.S`, with `#define TEST_NAME "<subject>"` before including
   `testmacros.h` and `exceptions.h`. Keep each file focused on one specific
   architectural rule, instruction group, or extension rather than combining
   unrelated subjects into a grab-bag file.
2. Add it to `rvy_tests` in `src/meson.build`: no version key if all CHERI
   versions have the behaviour, `'min_version': '<ver>'` naming the spec
   version that introduced it (with a comment explaining the behaviour change),
   or `'cheri_versions': ['0.9.9']` when a test is specific to one version.
   **A test not in that list never runs** (`python3 src/check-suite.py` checks
   this, and `python3 src/gen-test-list.py` via pre-commit keeps `TESTS.md`
   in sync).
3. Place exactly one `TRAP_HANDLER` or `TRAP_HANDLER_PCC` in the file.
4. End with `TEST_PASS`, and a `fail:` label reaching `TEST_FAIL`.

Number cases with `NEXT_TEST` rather than literals, so inserting one does not
renumber the rest, and give each one a description: it is what the TAP stream
calls the case, and is the first thing anyone reads when it fails. Say what
the case establishes rather than what it does, and keep it to one line. A
`NEXT_TEST` case may contain multiple `EXPECT_*` checks when testing the same
overall property (such as checking several input values or verifying multiple
fields of a result), whereas distinct rules or unrelated scenarios belong in
separate `NEXT_TEST` cases.

Use `EXPECT_*` macros (`EXPECT_TRAP`, `EXPECT_NO_TRAP`, `EXPECT_EQ`,
`EXPECT_ZERO`, `EXPECT_NONZERO`, `EXPECT_TAG`, etc.) for case checks so a
failing case is recorded in the TAP output (`tap_failed`) and remaining cases
still run. Reserve `ASSERT_*` (or jumping to `fail:`) for preconditions where
continuing execution is impossible, such as a failed control-flow transition or
a mode switch that subsequent cases depend on.

Use `lla` rather than `la` for symbol addresses so they always expand to
PC-relative `auipc` + `addi`.

## Cases a machine cannot run

Where a whole block of cases depends on something implementation-defined, do
not let it simply not happen: bracket it with `SKIPPABLE_BLOCK_BEGIN` and
`SKIPPABLE_BLOCK_SKIPPED "<reason>"` so the cases are still numbered and are
reported as TAP skips with the reason. The case numbers and the plan then mean
the same thing on every machine, and `test-xepc-detag` (whose IALIGN=32 block
needs a writable `misa.C`) is the worked example. The assembler does the
counting, so the block never has to say how many cases it holds.

This is for run-time differences. A subject that does not exist in a build at
all is an `#ifdef`, and those cases are simply not assembled.

## Version differences

Prefer writing a case so both versions can run it. Where they genuinely
differ, use `TRAP_CAP_<access>(<check>)`, which each version resolves to what
it can observe, or `#ifdef CHERI_093` around the individual case.

Reserve a file-level `#ifdef CHERI_093` / `#error` for tests whose *subject*
does not exist in 0.9.3, such as `misa.Y` or the `pte.rvy` field. Excluding a
whole file because a few cases do not apply loses the coverage that did.

## Implementation options

Where the specification explicitly permits more than one behaviour or machines
differ in console setup, `src/meson.build` instantiates `src/target-info.c.in`
(using `src/target-info.h` and `src/target-info.ld`) into a small per-machine
ELF loaded at `TARGET_INFO_ADDR` (`0x80100000`) alongside the test binary.
`console_init` probes `TARGET_INFO_ADDR` behind a trap handler and copies the
payload into a local `target_info` struct if it is accessible and carries
`TARGET_INFO_MAGIC`; if the second ELF is omitted or the address faults,
`target_info` starts all-zeroes (`console_init` then probes `UART_ADDR` and
enables both HTIF and UART if present), so zero in every flag field must select
the default spec-compliant behaviour. Read flags once with `LOAD_TARGET_FLAG`
into a named, poisoned saved register (as `test-svyrg` does with
`svyrg_conservative`) rather than building separate test binaries.

## Registers

`exceptions.h` reserves registers for the trap handlers and poisons their raw
names at the end of the header, so misuse is a build error rather than a
confusing failure. Tests have `s0`, `s1`, `s2`, `s7`, `a0`-`a7` and `t0`-`t4`;
`t5`/`t6` are handler scratch. Give a reserved register a `#define` name if a
test needs to track something across cases, as `expected_epc` does.

## What a test may assert

Only architectural behaviour. Anything that depends on the machine rather
than the architecture will pass on one emulator and fail on another:

- Whether an address is readable, writable, or exists at all. Assert that an
  access was not refused *on capability grounds*, not that it succeeded.
- Whether a region carries tags, or preserves capability stores. This follows
  from the memory region type, which a guest cannot see.
- The reset value of anything the test did not set itself, unless the test is
  specifically about reset values.

`.bss` is placed before `.tohost` in `link.ld` for this reason: HTIF needs a
page to itself, because data sharing it stops behaving like memory. Keep it
that way.

## Ordering and priority cases

When the point is *which* of two exceptions is reported, a single assertion
proves nothing, because it also passes when only one of them was ever
possible. Pair every such case with a control that removes the winning
condition and requires the loser to appear. `test-exception-priority` is the
worked example.

## Verify before committing

Run the pre-commit hooks (`prek run --all-files` or `pre-commit run --all-files`)
and the full suite on all four QEMU targets and the available Sail models
(0.9.3 and 0.9.9+):

```sh
prek run --all-files
./src/run-rvy-tests.sh /path/to/qemu/build
./src/run-rvy-tests.sh /path/to/sail_riscv_sim
```

Then mutation-check what you added: change the expected cause to the one you
believe loses, and confirm the test fails at that case number. A test that
still passes is not testing what its comment claims. This is worth the minute
it takes; several tests in this suite were wrong in exactly that way until
they were checked.

## Style

- Commit subjects are plain, with no tag or prefix, in UK English with `-ize`
  endings. Keep the body short, and about *why*, not what the diff shows.
- Comments state the important fact and stop. They describe the code as it
  is, never the debugging that produced it, prior versions, or that something
  was recently fixed.
- No em-dashes in comments or commit messages.
