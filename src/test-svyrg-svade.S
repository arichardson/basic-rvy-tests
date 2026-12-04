/* SPDX-License-Identifier: BSD-2-Clause
 *
 * Svyrg / pte.rvy tests (RV64 only; run with -cpu rv64,Svyrg=on,Svyrg_svade=on).
 *
 * Set up is the same as the base test-svyrg tests with Sv39 paging
 * with 1 GiB gigapage aliases of the RAM at PA 0x80000000.
 *
 * This tests the behaviour of pte.rvy bits with Svade semantics.
 * Note that QEMU < 8.0 does not support Svade/Svadu and falls back to
 * hardware update of the A/D bits.
 *
 *  All tests have pte yr=1 yrg=0 yw=1
 *  Svyrg Svade mode:
 *   - pte.yd=0 A/D=1 update: cap store traps, data store does not trap.
 *   - pte.yd=0 A/D=0 update: cap & data store trap.
 *   - pte.yd=1 A/D=1: no traps
 *   - pde.yd=1 A/D=0 update: cap & data store trap.
 *
 * Register use: s2 = tagged root capability, s1 = distinct tagged store
 * capability, s7 = is_qemu (target_info), a0-a7 = VA aliases of the test buffer.
 */
#define TEST_NAME "svyrg-svade"
#ifdef CHERI_093
#error "Requires RVY >= 0.9.7 for the 4-bit pte.rvy field and the Svyrg extension"
#endif
#include "testmacros.h"
#include "exceptions.h"

#define is_qemu s7
#pragma GCC poison s7

/* Leaf PTE bits: V|R|A|D = 0xC3, +W = 0xC7, +X = 0xCF, U = 0x10 */
#define PTE_LEAF_RWAD  0xC7
#define PTE_LEAF_RWXAD 0xCF
#define PTE_LEAF_RW    0x07
#define PTE_U_BIT      0x10
#define PTE_YR_BIT  (1 << 55)
#define PTE_YRG_BIT (1 << 56)
#define PTE_YW_BIT  (1 << 57)
#define PTE_YD_BIT  (1 << 58)
#define PTE_YRW     (PTE_YR_BIT | PTE_YW_BIT)

#define SSTATUS_SUM  (1 << 18)
#define SSTATUS_YRGE (1 << 59)
#define SSTATUS_SYRG (1 << 60)
#define SSTATUS_UYRG (1 << 61)

.macro CHECK_BUF_DATA load_alias, store_alias=a0
    ld   t0, 0(\load_alias)
    EXPECT_EQ t0, s1
    sd   zero, 0(\store_alias)
.endm

.macro CHECK_BUF_CAP load_alias, store_alias=a0
    LY   t0, 0(\load_alias)
    EXPECT_CAP_EQ t0, s1
    SY   zero, 0(\store_alias)
.endm

.macro CHECK_BUF_ZERO
    LY   t0, 0(a0)
    EXPECT_CAP_EQ t0, zero
    SY   zero, 0(a0)
.endm

/*
 * Initialize a0-a1 registers to the buffer alias pages
 * This is necessary because the some test macros will
 * trash argument registers.
 * a0 = buf (rwx no restrictons)
 * a1 = alias@index
 */
.macro INIT_BUF_ALIAS_REGS index
    /* VA aliases of the test buffer for each mapping */
    lla  a0, buf                 /* index 2: normal */
.if \index == 3
    li   t0, 0x40000000
    add  a1, a0, t0              /* index 3: yd=0 A/D=1 */
.elseif \index == 4
    li   t0, 0x80000000
    add  a1, a0, t0              /* index 4: yd=0 A/D=0 */
.elseif \index == 5
    li   t0, 0xC0000000
    add  a1, a0, t0              /* index 5: yd=1 A/D=1 */
.elseif \index == 6
    li   t0, 0x100000000
    add  a1, a0, t0              /* index 6: yd=1 A/D=0 */
.else
    .error "Invalid PTE index"
.endif
.endm

.option norvc
.section .text
.globl _start
_start:
    SETUP_TRAPS
    LOAD_TARGET_FLAG t0, TARGET_INFO_OFF_IMPL_ID
    mv   is_qemu, zero
    li   t1, TARGET_IMPL_QEMU
    bne  t0, t1, 1f
    li   is_qemu, 1
1:

    /* Keep a tagged root capability in s2 and a distinct store capability in s1. */
    csrrs s2, CSR_DDC, x0
    li   t0, 0xdeadbeef
    YADDRW s1, s2, t0

    PMP_ALLOW_ALL

    /* Enable CHERI and U-page access for S-mode. */
    li   t0, MENVCFG_CRE
    csrs CSR_MENVCFG, t0
    li   t0, SSTATUS_SUM
    csrs CSR_MSTATUS, t0

    /*
     * Build the Sv39 root table: gigapage leaves, all mapping
     * PA 0x80000000 (PPN 0x80000 -> PTE PPN field 0x80000 << 10).
     */
    lla   t0, pagetable
    li   t1, 0x80000 << 10
    /*
     * index 2, VA 0x0_80000000 (code + data): X, rvy = yd (pte.y). This is
     * the page the test itself runs from and it is used before YRGE is set,
     * so it must not carry any of the bits that Svyrg allocates: while YRGE
     * is clear they are reserved and using the page would fault.
     */
    li   t2, PTE_YRW | PTE_YD_BIT | PTE_LEAF_RWXAD
    or   t2, t2, t1
    sd   t2, 16(t0)
    /* index 3, VA 0x0_C0000000: rvy = yw|yr yrg=0 yd=0 A/D=1 */
    li   t2, PTE_YRW | PTE_LEAF_RWAD
    or   t2, t2, t1
    sd   t2, 24(t0 )
    /* index 4, VA 0x1_00000000: rvy = yw|yr yrg=0 yd=0 A/D=0 */
    li   t2, PTE_YRW | PTE_LEAF_RW
    or   t2, t2, t1
    sd   t2, 32(t0)
    /* index 5, VA 0x1_40000000: rvy = yw|yr yrg=0 yd=1 A/D=1 */
    li   t2, PTE_YRW | PTE_YD_BIT | PTE_LEAF_RWAD
    or   t2, t2, t1
    sd   t2, 40(t0)
    /* index 6, VA 0x1_80000000: rvy = yw|yr yrg=0 yd=1 A/D=0 */
    li   t2, PTE_YRW | PTE_YD_BIT | PTE_LEAF_RW
    or   t2, t2, t1
    sd   t2, 48(t0)

    /* satp = Sv39 | PPN(pagetable) */
    lla   t0, pagetable
    srli t0, t0, 12
    li   t1, 8 << 60
    or   t0, t0, t1
    csrw 0x180, t0               /* satp */
    sfence.vma

    /* Enable Svyrg */
    li   t0, SSTATUS_YRGE
    csrs sstatus, t0

    /* Enter S-mode */
    li   t0, 0x1800
    csrc CSR_MSTATUS, t0
    li   t0, 0x0800
    csrs CSR_MSTATUS, t0
    lla   t0, s_entry
    csrw CSR_MEPC, t0
    mret

s_entry:

    /* index 3: traps on cap store, not on data store */
    NEXT_TEST "YD=0 A/D=1 traps on cap store"
    INIT_BUF_ALIAS_REGS 3
    SY   s1, 0(a1)
    EXPECT_TRAP CAUSE_CHERI_STORE_PAGE

    NEXT_TEST "YD=0 A/D=1 succeeds with data store"
    INIT_BUF_ALIAS_REGS 3
    sd   s1, 0(a1)
    EXPECT_NO_TRAP
    CHECK_BUF_DATA a0

    NEXT_TEST "YD=0 A/D=1 succeeds with untagged cap store"
    INIT_BUF_ALIAS_REGS 3
    YHIR t1, s1
    YHIW t1, s1, t1
    SY   t1, 0(a1)
    EXPECT_NO_TRAP
    LY   t2, 0(a1)
    EXPECT_EQ t1, t2
    SY   zero, 0(a0) /* reset buf */

    NEXT_TEST "YD=0 faults a tagged amoswap.y"
    INIT_BUF_ALIAS_REGS 3
    POISON_REG t1
    AMOSWAP_Y t1, a1, s1
    EXPECT_TRAP CAUSE_CHERI_STORE_PAGE
    CHECK_POISON_REG t1
    CHECK_BUF_ZERO

    NEXT_TEST "YD=0 faults a tagged sc.y"
    INIT_BUF_ALIAS_REGS 3
    LR_Y t1, a1
    POISON_REG t1
    SC_Y t1, a1, s1 /* reserved tagged sc.y -> trap */
    EXPECT_TRAP CAUSE_CHERI_STORE_PAGE
    CHECK_POISON_REG t1
    CHECK_BUF_ZERO

    NEXT_TEST "YD=0 allows an untagged sc.y"
    INIT_BUF_ALIAS_REGS 3
    LR_Y t1, a1
    SC_Y t1, a1, x0 /* reserved untagged sc.y -> succeeds */
    EXPECT_NO_TRAP
    EXPECT_ZERO t1

    NEXT_TEST "YD=0 allows a tagged sy when authorizing capability lacks PERM_C"
    INIT_BUF_ALIAS_REGS 3
    YMODESWY
    YADDRW t3, s2, a1
    li   t0, PERM_C
    YPERMC t3, t3, t0            /* t3 lacks PERM_C so will_store_tag is false */
    SY   s2, 0(t3)
    EXPECT_NO_TRAP
    YMODESWI
    LY   t1, 0(a1)
    EXPECT_TAG t1, 0             /* stored without tag */

    /* index 4: traps on cap and data stores */
    NEXT_TEST "YD=0 A/D=0 traps on cap store"
    INIT_BUF_ALIAS_REGS 4
    SY   s1, 0(a1)
    EXPECT_TRAP CAUSE_CHERI_STORE_PAGE

    SKIPPABLE_BLOCK_BEGIN
    bnez is_qemu, .Zskip_ydad_clr_data_trap

    NEXT_TEST "YD=0 A/D=0 traps on data store"
    INIT_BUF_ALIAS_REGS 4
    sd   s1, 0(a1)
    EXPECT_TRAP CAUSE_STORE_PAGE_FAULT

    j .Zdone_ydad_clr_data_trap
.Zskip_ydad_clr_data_trap:
    SKIPPABLE_BLOCK_SKIPPED "A/D Svade not implemented"
.Zdone_ydad_clr_data_trap:

    /* index 5: allows cap and data stores */
    NEXT_TEST "YD=1 A/D=1 does not trap on cap store"
    INIT_BUF_ALIAS_REGS 5
    SY   s1, 0(a1)
    EXPECT_NO_TRAP
    CHECK_BUF_CAP a0

    NEXT_TEST "YD=1 A/D=1 does not trap on data store"
    INIT_BUF_ALIAS_REGS 5
    sd   s1, 0(a1)
    EXPECT_NO_TRAP
    CHECK_BUF_DATA a0

    /* index 6: traps cap and data stores */

    SKIPPABLE_BLOCK_BEGIN
    bnez is_qemu, .Zskip_ad_clr_trap

    NEXT_TEST "YD=1 A/D=0 traps on cap store"
    INIT_BUF_ALIAS_REGS 6
    SY   s1, 0(a1)
    EXPECT_TRAP CAUSE_CHERI_STORE_PAGE

    NEXT_TEST "YD=1 A/D=0 traps on data store"
    INIT_BUF_ALIAS_REGS 6
    sd   s1, 0(a1)
    EXPECT_TRAP CAUSE_STORE_PAGE_FAULT

    j .Zdone_ad_clr_trap
.Zskip_ad_clr_trap:
    SKIPPABLE_BLOCK_SKIPPED "A/D Svade not implemented"
.Zdone_ad_clr_trap:

    lla   m_continue, m_done
    ecall
m_done:
    TEST_PASS
fail:
    /*
     * Everything above runs in S-mode with paging on, where the finisher
     * device is not mapped, so get back to M-mode before reporting.
     */
    li   t0, (1 << 17)
    lla   m_continue, m_fail
    ecall
m_fail:
    csrc CSR_MSTATUS, t0
    TEST_FAIL

TRAP_HANDLER

.section .bss
.balign 4096
pagetable:
    .space 4096
.balign 16
buf:
    .space 64
