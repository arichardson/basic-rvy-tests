# RVY (CHERI for RISC-V) bare-metal test suite: builds and runs the tests
# under tests/rvy/*.S against the riscv64y-softmmu / riscv32y-softmmu
# emulators using run-rvy-tests.sh.
#
# This needs a bare-metal RISC-V clang (no CHERI support required; all RVY
# instructions are emitted via .insn). -Drvy_test_cc=/path/to/clang selects
# one explicitly (hard error if it doesn't support RISC-V); left at its
# default (empty), the suite instead auto-detects a working clang and is
# silently skipped if none is found -- so a plain `ninja test` doesn't
# break on machines without one.
#
# Apple's system clang (/usr/bin/clang) is normally built without the
# RISC-V backend, so on macOS we look for Homebrew's llvm formula
# (`brew install llvm`) before falling back to whatever "clang" resolves
# to on PATH.
#
# Once enabled, `ninja test` / `meson test --suite rvy` runs it, and (via
# the usual meson->make bridge) so does `make check-rvy` -- handy for CI.

fs = import('fs')
rvy_test_cc_path = get_option('rvy_test_cc')
if rvy_test_cc_path in ['false', 'disabled', 'no']
  rvy_candidates = []
  rvy_test_cc_required = false
elif rvy_test_cc_path != ''
  rvy_candidates = [rvy_test_cc_path]
  rvy_test_cc_required = true
else
  rvy_candidates = []
  if host_machine.system() == 'darwin'
    brew = find_program('brew', required: false)
    if brew.found()
      brew_llvm = run_command(brew, '--prefix', 'llvm', check: false)
      if brew_llvm.returncode() == 0
        rvy_candidates += [brew_llvm.stdout().strip() / 'bin' / 'clang']
      endif
    endif
  endif
  rvy_candidates += ['clang']
  rvy_test_cc_required = false
endif

rvy_src_dir = meson.current_source_dir()
rvy_probe_src = files('probe.S')
rvy_test_cc_found = false
foreach candidate : rvy_candidates
  cand_prog = find_program(candidate, required: false)
  if cand_prog.found()
    probe = run_command(cand_prog, '--target=riscv64', '-march=rv64g',
                        '-mno-relax', '-c', '-o', '/dev/null', rvy_probe_src,
                        check: false)
    if probe.returncode() == 0
      rvy_test_cc = cand_prog
      rvy_test_cc_found = true
      break
    elif rvy_test_cc_required
      error('-Drvy_test_cc=@0@ does not support RISC-V:\n@1@'
           .format(candidate, probe.stderr().strip()))
    endif
  elif rvy_test_cc_required
    error('-Drvy_test_cc: @0@ not found'.format(candidate))
  endif
endforeach

if rvy_test_cc_found
  rvy_run_test = find_program(rvy_src_dir / 'run-rvy-test.sh')
  rvy_machines = ['virt', 'spike']

  # Every case, and which (xlen, CHERI version) profiles it applies to; a key
  # left out defaults to both xlens and all CHERI versions. Set 'min_version'
  # when a test's subject was introduced in a later version, and
  # 'cheri_versions' when a test is specific to particular version(s). This is
  # the canonical list -- a test not named here never runs.
  rvy_tests = [
    {'name': 'test-loadstore-x0'},
    {'name': 'test-amo-cbo-causes'},
    {'name': 'test-cap-misaligned'},
    {'name': 'test-cbo-causes'},
    {'name': 'test-cbo-menvcfg'},
    {'name': 'test-cap-loadstore-perms'},
    {'name': 'test-lr-sc-reservation'},
    {'name': 'test-unaligned-store-tags'},
    {'name': 'test-bounds-causes'},
    {'name': 'test-pcc-bounds-fetch'},
    {'name': 'test-insn-encodings'},
    {'name': 'test-branches'},
    {'name': 'test-branch-misaligned'},
    {'name': 'test-cap-ops'},
    {'name': 'test-bounds-ops'},
    {'name': 'test-cap-add'},
    {'name': 'test-seal-unseal'},
    {'name': 'test-cap-perms'},
    {'name': 'test-cap-ops-failures'},
    {'name': 'test-representable-range'},
    {'name': 'test-ddc-access'},
    {'name': 'test-cap-roundtrip'},
    {'name': 'test-cap-reset-regression'},
    {'name': 'test-asr'},
    {'name': 'test-cap-csrs'},
    {'name': 'test-console', 'test_without_target_info': true},
    {'name': 'test-cbo-bounds'},
    {'name': 'test-xepc-detag'},
    {'name': 'test-xtvec-detag'},
    {'name': 'test-csr-same-block'},
    {'name': 'test-jalr-unseal'},
    {'name': 'test-local-global',
     'qemu_variants': {
       '': ['-global', 'riscv-cpu.Zylg=true'],
       '-no-zylg': ['-global', 'riscv-cpu.Zylg=false'],
     }},
    {'name': 'test-rvc'},
    {'name': 'test-fp-loadstore'},
    {'name': 'test-hints'},
    {'name': 'test-int-amo', 'xlens': [64]},
    {'name': 'test-noncanonical-addr', 'xlens': [64],
     'qemu_args': ['-cpu', 'rv64']},
    # 0.9.6 removed capability checks from branches, jumps, and xRET so target
    # faults are taken on instruction fetch, split CHERI fault causes into
    # mcause 24-28 and 33-36, and defined the synchronous exception priority
    # table.
    {'name': 'test-branch-target-faults', 'min_version': '0.9.6'},
    {'name': 'test-exception-priority', 'min_version': '0.9.6'},
    {'name': 'test-ifetch-exception-priority', 'min_version': '0.9.6',
     'qemu_variants': {
       '': [],
       '-no-pmp': ['-global', 'riscv-cpu.pmp=false'],
     }},
    {'name': 'test-xepc-return', 'min_version': '0.9.6'},
    # 0.9.7 replaced the 1-bit/3-bit PTE layout with the 4-bit pte.rvy field
    # (yd, yw, yrg, yr in bits 58:55) and defined the Svyrg extension (RV64
    # only). The "any" CPU has no supervisor mode, so this needs the default
    # CPU model.
    {'name': 'test-svyrg', 'min_version': '0.9.7', 'xlens': [64],
     'qemu_args': ['-cpu', 'rv64,Svyrg=on']},
    # Note: qemu < 8.0 does not support Svade/Svadu, proper flags must be
    # used when we reach that version.
    {'name': 'test-svyrg-svade', 'min_version': '0.9.7', 'xlens': [64],
     'qemu_args': ['-cpu', 'rv64,Svyrg=on,Svyrg_svade=on']},
    {'name': 'test-svyrg-svadu', 'min_version': '0.9.7', 'xlens': [64],
     'qemu_args': ['-cpu', 'rv64,Svyrg=on,Svyrg_svade=off']},
    {'name': 'test-translation-priority', 'min_version': '0.9.7',
     'xlens': [64], 'qemu_args': ['-cpu', 'rv64,Svyrg=on']},
    # 0.9.9 made misa.Y reset to 1, gated clearing misa.Y on pc/ddc/xtvec/xepc
    # holding root capabilities, and moved menvcfg.Y from bit 28 (0.9.3 CRE) to
    # bit 9. Without Zyhybrid the hart resets into capability mode, where
    # QEMU's integer MROM reset stub (ld/lw t0, 24(t0); jr t0) faults on the
    # untagged jump target; set the reset PC directly to the ELF entry point
    # instead.
    {'name': 'test-misa-y', 'min_version': '0.9.9',
     'qemu_variants': {
       '': ['-global', 'riscv-cpu.Zyhybrid=true'],
       '-no-zyhybrid': ['-global', 'riscv-cpu.Zyhybrid=false',
                        '-device', 'loader,addr=0x80000000,cpu-num=0'],
     }},
    # BEQ/BNE with rs1 <= rs2 in capability mode was reserved in 0.9.6-0.9.9 and
    # removed in 0.9.10.
    {'name': 'test-reserved-branches', 'cheri_versions': ['0.9.9']},
  ]

  rvy_version_cflags = {
    '0.9.3': ['-DCHERI_093'],
    '0.9.9': ['-DCHERI_099'],
    '0.9.10': ['-DCHERI_0910'],
  }
  used_as_qemu_submodule = is_variable('emulators')
  rvy_enabled_cheri_versions = used_as_qemu_submodule ? rvy_version_cflags.keys() : get_option('cheri_versions')

  # Build one set of ELF files per enabled CHERI version in its own
  # subdirectory (<build>/src/<version>/). Standalone builds enable
  # build_by_default so `ninja -C build` produces the ELFs without needing an
  # emulator; when included as QEMU's tests/rvy submodule, only the ELFs pulled
  # in by active test() targets are built.
  rvy_depend_files = files('link.ld', 'testmacros.h', 'exceptions.h',
                           'console.h', 'rvy-insns.h', 'target-info.h')
  rvy_elf_targets = {}
  foreach rvy_cheri_ver : rvy_enabled_cheri_versions
    rvy_ver_elfs = []
    rvy_cflags_cheri = rvy_version_cflags[rvy_cheri_ver]
    foreach t : rvy_tests
      xlens = t.get('xlens', [32, 64])
      if 'min_version' in t and rvy_cheri_ver.version_compare('<' + t['min_version'])
        continue
      endif
      if 'cheri_versions' in t and rvy_cheri_ver not in t['cheri_versions']
        continue
      endif
      foreach xlen : xlens
        march = xlen == 32 ? 'rv32g' : 'rv64g'
        profile = ('@0@_@1@_@2@'.format(t['name'], xlen, rvy_cheri_ver)).underscorify()
        elf_name = ('@0@_@1@'.format(t['name'], xlen)).underscorify() + '.elf'
        elf_tgt = custom_target(
          profile + '.elf',
          input: [t['name'] + '.S', 'console.S'],
          output: elf_name,
          build_subdir: rvy_cheri_ver, # requires Meson >= 1.10.0
          command: [rvy_test_cc, '--target=riscv' + xlen.to_string(),
                    '-march=' + march, '-mno-relax'] + rvy_cflags_cheri +
                   ['-nostdlib', '-static', '-fuse-ld=lld',
                    '-Wl,-T,' + (rvy_src_dir / 'link.ld'),
                    '@INPUT@', '-o', '@OUTPUT@'],
          depend_files: rvy_depend_files,
          build_by_default: not used_as_qemu_submodule,
        )
        rvy_elf_targets += {profile: elf_tgt}
        rvy_ver_elfs += [elf_tgt]
      endforeach
    endforeach
    alias_target('rvy-elfs-' + rvy_cheri_ver, rvy_ver_elfs)
  endforeach

  # Which emulators to test against, and the (xlen, CHERI version, harness)
  # profile each implies.
  rvy_qemu_targets = ['riscv64y', 'riscv32y',
                      'riscv64cheristd', 'riscv32cheristd']
  rvy_emulators_to_test = []
  if used_as_qemu_submodule
    # Included from QEMU's build: the target name says the profile exactly.
    # riscv{64,32}y defaults to 0.9.10 and also runs 0.9.9 via rvy_spec=0.9.9.
    foreach target_base : rvy_qemu_targets
      if (target_base + '-softmmu') in target_dirs
        rvy_emulator = emulators['qemu-system-' + target_base]
        xlen = target_base.contains('riscv32') ? 32 : 64
        if target_base.contains('cheristd')
          rvy_emulators_to_test += [{
            'label': target_base,
            'path': rvy_emulator.full_path(),
            'depends': [rvy_emulator],
            'xlen': xlen,
            'cheri_version': '0.9.3',
            'harness': 'qemu',
          }]
        else
          rvy_emulators_to_test += [
            {
              'label': target_base,
              'path': rvy_emulator.full_path(),
              'depends': [rvy_emulator],
              'xlen': xlen,
              'cheri_version': '0.9.10',
              'harness': 'qemu',
              'qemu_args': ['-global', 'riscv-cpu.rvy_spec=0.9.10'],
            },
            {
              'label': target_base + '-0.9.9',
              'path': rvy_emulator.full_path(),
              'depends': [rvy_emulator],
              'xlen': xlen,
              'cheri_version': '0.9.9',
              'harness': 'qemu',
              'qemu_args': ['-global', 'riscv-cpu.rvy_spec=0.9.9'],
            },
          ]
        endif
      endif
    endforeach
  else
    # Standalone: -Dqemu takes one or more QEMU build/install directories or
    # qemu-system-* binary paths, and -Dsail_0910 / -Dsail_099 / -Dsail_093
    # point at the Sail simulators. Both a QEMU build root and an SDK bin/
    # directory have qemu-system-riscv{64,32}{y,cheristd} at the top level
    # (and an install prefix has them under bin/). Default paths under
    # ~/cheri/output/sdk/bin are only probed when -Dinfer_test_binary_paths=true
    # is explicitly set.
    qemu_opts = get_option('qemu')
    sail_0910 = get_option('sail_0910')
    sail_099 = get_option('sail_099')
    sail_093 = get_option('sail_093')
    infer_paths = get_option('infer_test_binary_paths')

    if (qemu_opts.length() == 0 and sail_0910.length() == 0 and
        sail_099.length() == 0 and sail_093.length() == 0 and not infer_paths)
      message('no emulator given: building test ELFs only; pass -Dqemu=..., ' +
              '-Dsail_0910=..., -Dsail_099=..., or -Dsail_093=... to also register test targets')
    else
      qemu_inputs = qemu_opts
      if qemu_inputs.length() == 0 and infer_paths
        rvy_sdk_bin = fs.expanduser('~/cheri/output/sdk/bin')
        if fs.is_dir(rvy_sdk_bin)
          qemu_inputs = [rvy_sdk_bin]
        endif
      endif

      qemu_bins = []
      foreach qemu_entry : qemu_inputs
        qemu_path = fs.expanduser(qemu_entry)
        if fs.is_file(qemu_path)
          qemu_bins += [qemu_path]
        elif fs.is_dir(qemu_path)
          qemu_found = 0
          foreach target_base : rvy_qemu_targets
            bin_name = 'qemu-system-' + target_base
            cand = ''
            foreach subpath : [bin_name, 'bin' / bin_name,
                               (target_base + '-softmmu') / bin_name]
              if cand == '' and fs.exists(qemu_path / subpath)
                cand = qemu_path / subpath
              endif
            endforeach
            if cand != ''
              qemu_found += 1
              qemu_bins += [cand]
            endif
          endforeach
          if qemu_opts.length() == 0 and qemu_found > 0
            message('inferred QEMU build(s) under ' + qemu_path)
          elif qemu_opts.length() > 0 and qemu_found == 0
            error('-Dqemu=@0@ contains no qemu-system-riscv{64,32}{y,cheristd} binaries'
                  .format(qemu_entry))
          endif
        elif qemu_opts.length() > 0
          error('-Dqemu: @0@ not found'.format(qemu_entry))
        endif
      endforeach

      foreach qemu_bin : qemu_bins
        dev_help = run_command(qemu_bin, '-device', 'any-riscv-cpu,help', check: false)
        cpu_help = run_command(qemu_bin, '-cpu', 'help', check: false)
        dev_out = dev_help.stdout() + dev_help.stderr()
        cpu_out = cpu_help.stdout()
        xlen = cpu_out.contains('rv32') ? 32 : 64
        if dev_out.contains('rvy_spec')
          rvy_emulators_to_test += [
            {
              'label': 'riscv@0@y'.format(xlen),
              'path': qemu_bin,
              'depends': [],
              'xlen': xlen,
              'cheri_version': '0.9.10',
              'harness': 'qemu',
              'qemu_args': ['-global', 'riscv-cpu.rvy_spec=0.9.10'],
            },
            {
              'label': 'riscv@0@y-0.9.9'.format(xlen),
              'path': qemu_bin,
              'depends': [],
              'xlen': xlen,
              'cheri_version': '0.9.9',
              'harness': 'qemu',
              'qemu_args': ['-global', 'riscv-cpu.rvy_spec=0.9.9'],
            },
          ]
        elif dev_out.contains('cheri_pte') or dev_out.contains('Zyhybrid')
          rvy_emulators_to_test += [{
            'label': 'riscv@0@cheristd'.format(xlen),
            'path': qemu_bin,
            'depends': [],
            'xlen': xlen,
            'cheri_version': '0.9.3',
            'harness': 'qemu',
          }]
        else
          error('@0@ does not support RVY (rvy_spec) or CHERI 0.9.3'.format(qemu_bin))
        endif
      endforeach

      rvy_sail_bin_names = ['sail_riscv_sim', 'riscv_sim_rv64d', 'riscv_sim_rv32d',
                            'cheri_riscv_sim_RV64', 'cheri_riscv_sim_RV32']
      foreach sail_opt : [
        {'opt': 'sail_0910', 'label': 'sail-0.9.10', 'cheri_version': '0.9.10'},
        {'opt': 'sail_099', 'label': 'sail-0.9.9', 'cheri_version': '0.9.9'},
        {'opt': 'sail_093', 'label': 'sail-0.9.3', 'cheri_version': '0.9.3'},
      ]
        sail_bins = []
        foreach sail_entry : get_option(sail_opt['opt'])
          sail_path = fs.expanduser(sail_entry)
          if fs.is_file(sail_path)
            sail_bins += [sail_path]
          elif fs.is_dir(sail_path)
            sail_found = 0
            foreach bin_name : rvy_sail_bin_names
              cand = ''
              foreach subpath : [bin_name, 'c_emulator' / bin_name, 'bin' / bin_name]
                if cand == '' and fs.exists(sail_path / subpath)
                  cand = sail_path / subpath
                endif
              endforeach
              if cand != ''
                sail_found += 1
                sail_bins += [cand]
                if bin_name == 'sail_riscv_sim'
                  break
                endif
              endif
            endforeach
            if sail_found == 0
              error('-D@0@=@1@ contains no Sail simulator binaries'
                    .format(sail_opt['opt'], sail_entry))
            endif
          else
            error('-D@0@: @1@ not found'.format(sail_opt['opt'], sail_entry))
          endif
        endforeach

        foreach sail_bin : sail_bins
          arch_probe = run_command(sail_bin, '-a', check: false)
          arch_str = arch_probe.stdout().strip()
          if arch_probe.returncode() == 0 and (arch_str == 'RV32' or arch_str == 'RV64')
            xlen = arch_str == 'RV32' ? 32 : 64
            rvy_emulators_to_test += [{
              'label': '@0@-rv@1@'.format(sail_opt['label'], xlen),
              'path': sail_bin,
              'depends': [],
              'xlen': xlen,
              'cheri_version': sail_opt['cheri_version'],
              'harness': 'sail',
              'svyrg_traps_conservatively': true,
            }]
          else
            cfg_probe = run_command(sail_bin, '--print-default-config', check: false)
            if cfg_probe.returncode() == 0
              sail_bin_dir = fs.parent(sail_bin)
              rv32_cfg = ''
              foreach cfg_rel : ['../share/sail_riscv/config/rv32d.json',
                                 '../config/rv32d.json',
                                 '../../config/rv32d.json',
                                 'config/rv32d.json']
                if rv32_cfg == '' and fs.exists(sail_bin_dir / cfg_rel)
                  rv32_cfg = sail_bin_dir / cfg_rel
                endif
              endforeach
              if rv32_cfg == ''
                error('could not find rv32d.json relative to ' + sail_bin)
              endif
              rvy_emulators_to_test += [
                {
                  'label': '@0@-rv64'.format(sail_opt['label']),
                  'path': sail_bin,
                  'depends': [],
                  'xlen': 64,
                  'cheri_version': sail_opt['cheri_version'],
                  'harness': 'sail',
                  'svyrg_traps_conservatively': true,
                },
                {
                  'label': '@0@-rv32'.format(sail_opt['label']),
                  'path': sail_bin,
                  'depends': [],
                  'xlen': 32,
                  'cheri_version': sail_opt['cheri_version'],
                  'harness': 'sail',
                  'sail_args': ['--config', rv32_cfg],
                  'svyrg_traps_conservatively': true,
                },
              ]
            else
              sail_name = fs.name(sail_bin)
              xlen = (sail_name.contains('riscv32') or sail_name.contains('rv32') or
                      sail_name.contains('RV32')) ? 32 : 64
              rvy_emulators_to_test += [{
                'label': '@0@-rv@1@'.format(sail_opt['label'], xlen),
                'path': sail_bin,
                'depends': [],
                'xlen': xlen,
                'cheri_version': sail_opt['cheri_version'],
                'harness': 'sail',
                'svyrg_traps_conservatively': true,
              }]
            endif
          endif
        endforeach
      endforeach

      if rvy_emulators_to_test.length() == 0
        error('no emulators found under ~/cheri/output/sdk/bin; pass -Dqemu=..., ' +
              '-Dsail_0910=..., -Dsail_099=..., or -Dsail_093=... explicitly')
      endif
    endif
  endif

  rvy_target_info_elfs = {}
  foreach emulator : rvy_emulators_to_test
    march = emulator['xlen'] == 32 ? 'rv32g' : 'rv64g'
    machines = emulator['harness'] == 'sail' ? ['sail'] : rvy_machines
    foreach machine : machines
      info_slug = (emulator['harness'] == 'sail' ? emulator['label'] :
                   'qemu_@0@_@1@'.format(emulator['label'], machine)).underscorify()
      if info_slug not in rvy_target_info_elfs
        target_info_c = configure_file(
          input: 'target-info.c.in',
          output: 'target_info_' + info_slug + '.c',
          configuration: {
            'IMPL_ID': emulator['harness'] == 'sail' ? 'TARGET_IMPL_SAIL' : 'TARGET_IMPL_QEMU',
            'UART_ADDR': machine == 'virt' ? '0x10000000' : '0',
            'HAS_HTIF': machine == 'virt' ? 'false' : 'true',
            'SVYRG_TRAPS_CONSERVATIVELY': emulator.get('svyrg_traps_conservatively', false) ? 'true' : 'false',
            'CAP_MODE_X0_TAG_FAULT': emulator.get('cap_mode_x0_tag_fault',
                                                  emulator['cheri_version'] == '0.9.3') ? 'true' : 'false',
          },
        )
        rvy_target_info_elfs += {
          info_slug: custom_target(
            'target_info_' + info_slug + '.elf',
            input: target_info_c,
            output: 'target_info_' + info_slug + '.elf',
            command: [rvy_test_cc, '--target=riscv' + emulator['xlen'].to_string(),
                      '-march=' + march, '-mno-relax', '-std=c11',
                      '-I' + rvy_src_dir, '-ffreestanding', '-nostdlib',
                      '-static', '-fuse-ld=lld',
                      '-Wl,-T,' + (rvy_src_dir / 'target-info.ld'),
                      '@INPUT@', '-o', '@OUTPUT@'],
            depend_files: files('target-info.h', 'target-info.ld'),
            build_by_default: not used_as_qemu_submodule,
          ),
        }
      endif
    endforeach
    foreach t : rvy_tests
      profile = ('@0@_@1@_@2@'.format(t['name'], emulator['xlen'], emulator['cheri_version'])).underscorify()
      if profile not in rvy_elf_targets
        continue
      endif
      elf = rvy_elf_targets[profile]

      test_id = 'rvy-' + emulator['label'] + '-' + t['name']
      variants = [false]
      if t.get('test_without_target_info', false)
        variants += [true]
      endif
      foreach no_info : variants
        suffix = no_info ? '-no-target-info' : ''
        if emulator['harness'] == 'sail'
          info_elf = rvy_target_info_elfs[emulator['label'].underscorify()]
          run_args = no_info ? [] : ['--extra-elf', info_elf]
          deps = no_info ? emulator['depends'] : emulator['depends'] + [info_elf]
          test(test_id + suffix, rvy_run_test,
               args: run_args + ['sail', emulator['path'], elf,
                                 get_option('rvy_sail_insn_limit').to_string()] +
                     emulator.get('sail_args', []),
               depends: deps,
               timeout: get_option('rvy_test_timeout'),
               protocol: 'tap',
               suite: ['rvy'])
        else
          qemu_variants = t.get('qemu_variants', {'': t.get('qemu_args', [])})
          foreach variant_suffix, variant_args : qemu_variants
            qemu_args = emulator.get('qemu_args', []) + variant_args
            foreach machine : rvy_machines
              info_elf = rvy_target_info_elfs['qemu_@0@_@1@'.format(emulator['label'], machine).underscorify()]
              run_args = no_info ? [] : ['--extra-elf', info_elf]
              deps = no_info ? emulator['depends'] : emulator['depends'] + [info_elf]
              test(test_id + variant_suffix + suffix + '-' + machine, rvy_run_test,
                   args: run_args + ['qemu', emulator['path'], elf, machine] + qemu_args,
                   depends: deps,
                   timeout: get_option('rvy_test_timeout'),
                   protocol: 'tap',
                   suite: ['rvy'])
            endforeach
          endforeach
        endif
      endforeach
    endforeach
  endforeach
endif
