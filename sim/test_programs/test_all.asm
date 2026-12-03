; =============================================================================
; Comprehensive Self-Checking Test Suite for SuperScalar (RISC + 128-bit SIMD)
; =============================================================================
; Covers all 63 instructions in the ISA:
;   - Special      : nop, halt
;   - Scalar ALU   : add, sub, cmp, and, or, xor, nor, not,
;                    sll, srl, sra, sllv, srlv, srav,
;                    lui, addi, andi, ori, xori, nori, decj
;   - Scalar MUL   : mul, mac
;   - Cond. Moves  : cmovz, cmovn, cmovg, cmovl
;   - Control Flow : j, jal, jr, bz, bn, bg, bl
;   - Memory       : lb, lbi, lw, lwi, lv, lvi, sb, sbi, sw, swi, sv, svi
;   - SIMD / Vec   : splat, splati, addv, subv, andv, orv, xorv, norv,
;                    valign, mulv, macv, reds, reda, redo, redx
;
; Status & Result Inspection (at S_HALT):
;   - r12 (rgp)       : Failure bitmask (0x00000000 = ALL PASSED)
;   - r14 (rfp)       : Total individual checks passed (expected = 111)
;   - test_status[0]  : 0x600D600D on PASS, 0xBAD0DEAD on FAIL
;   - test_status[4]  : Failure bitmask (copy of r12)
;   - test_status[8]  : Total checks passed (copy of r14)
; =============================================================================

.data
.align 4
vec_a:       .vec 10, -20, 30, -40
vec_b:       .vec 1, 2, 3, 4
vec_acc:     .vec 100, 200, 300, 400
vec_logic:   .vec 0xFF00000F, 0x00FF000F, 0x0000FF0F, 0xF0F0F00F

word_arr:    .word 0x11223344, -15, 0xAABBCCDD, 42
byte_arr:    .byte 0x12, 0xAB, 0x7F, 0x80, 0x00, 0xFF

.align 4
scratch_vec: .space 32
scratch_mem: .space 16
stack_mem:   .space 64
stack_top:   .word 0

.align 4
test_status: .space 16

.text
main:
    nop
    addi    r12, r0, 0              ; r12 (gp) = failure bitmask
    addi    r14, r0, 0              ; r14 (fp) = pass counter
    addi    sp,  r0, stack_top      ; r13 (sp) = top of stack

; =============================================================================
; Group 1 (Bit 0 = 0x0001): r0 hardwired-zero, lui, addi, add, sub
; =============================================================================
group1:
    addi    r8, r0, 0x0001

    ; Verify r0 ignores writes
    addi    r0, r0, 123
    add     r9, r0, r0
    addi    r10, r0, 0
    jal     check_eq

    ; Verify lui independently of lui (expected 0x10000 = 65536)
    lui     r9, 1
    addi    r10, r0, 16384
    add     r10, r10, r10
    add     r10, r10, r10
    jal     check_eq

    ; Verify ori zero-extends bit 15 (0x8000 -> 0x00008000, not 0xFFFF8000)
    ori     r9, r0, 0x8000
    addi    r10, r0, 16384
    add     r10, r10, r10
    jal     check_eq

    ; Verify addi, add, sub with positive & negative operands
    addi    r1, r0, 150
    addi    r2, r0, -45
    add     r9, r1, r2              ; 150 + (-45) = 105
    addi    r10, r0, 105
    jal     check_eq

    sub     r9, r2, r1              ; -45 - 150 = -195
    addi    r10, r0, -195
    jal     check_eq

    sub     r9, r1, r2              ; 150 - (-45) = 195
    addi    r10, r0, 195
    jal     check_eq

; =============================================================================
; Group 2 (Bit 1 = 0x0002): Scalar Logic (and, or, xor, nor, not, andi..nori)
; =============================================================================
group2:
    addi    r8, r0, 0x0002

    lui     r1, 0x00FF
    ori     r1, r1, 0x00F0          ; r1 = 0x00FF00F0
    lui     r2, 0x0F0F
    ori     r2, r2, 0x0FF0          ; r2 = 0x0F0F0FF0

    and     r9, r1, r2              ; 0x000F00F0
    lui     r10, 0x000F
    ori     r10, r10, 0x00F0
    jal     check_eq

    or      r9, r1, r2              ; 0x0FFF0FF0
    lui     r10, 0x0FFF
    ori     r10, r10, 0x0FF0
    jal     check_eq

    xor     r9, r1, r2              ; 0x0FF00F00
    lui     r10, 0x0FF0
    ori     r10, r10, 0x0F00
    jal     check_eq

    nor     r9, r1, r2              ; 0xF000F00F
    lui     r10, 0xF000
    ori     r10, r10, 0xF00F
    jal     check_eq

    not     r9, r1                  ; ~0x00FF00F0 = 0xFF00FF0F
    lui     r10, 0xFF00
    ori     r10, r10, 0xFF0F
    jal     check_eq

    ; Immediate logic (ze_imm = 0x0000F0FF)
    andi    r9, r2, 0xF0FF          ; 0x000000F0
    addi    r10, r0, 0x00F0
    jal     check_eq

    ori     r9, r2, 0xF0FF          ; 0x0F0FFFFF
    lui     r10, 0x0F0F
    ori     r10, r10, 0xFFFF
    jal     check_eq

    xori    r9, r2, 0xF0FF          ; 0x0F0FFF0F
    lui     r10, 0x0F0F
    ori     r10, r10, 0xFF0F
    jal     check_eq

    nori    r9, r2, 0xF0FF          ; 0xF0F00000
    lui     r10, 0xF0F0
    jal     check_eq

; =============================================================================
; Group 3 (Bit 2 = 0x0004): Shifter (sll, srl, sra, sllv, srlv, srav)
; =============================================================================
group3:
    addi    r8, r0, 0x0004

    lui     r1, 0x8000
    ori     r1, r1, 0x00F0          ; r1 = 0x800000F0

    sll     r9, r1, 4               ; 0x00000F00
    addi    r10, r0, 0x0F00
    jal     check_eq

    srl     r9, r1, 4               ; 0x0800000F (zero-filled)
    lui     r10, 0x0800
    ori     r10, r10, 0x000F
    jal     check_eq

    sra     r9, r1, 4               ; 0xF800000F (sign-extended)
    lui     r10, 0xF800
    ori     r10, r10, 0x000F
    jal     check_eq

    srl     r9, r1, 31              ; 0x00000001
    addi    r10, r0, 1
    jal     check_eq

    sra     r9, r1, 31              ; 0xFFFFFFFF (-1)
    addi    r10, r0, -1
    jal     check_eq

    ; Variable shifts (verify rt[4:0] masking with non-zero upper bits)
    lui     r2, 0xDEAD
    ori     r2, r2, 0x0004          ; r2[4:0] = 4

    sllv    r9, r1, r2              ; 0x00000F00
    addi    r10, r0, 0x0F00
    jal     check_eq

    srlv    r9, r1, r2              ; 0x0800000F
    lui     r10, 0x0800
    ori     r10, r10, 0x000F
    jal     check_eq

    srav    r9, r1, r2              ; 0xF800000F
    lui     r10, 0xF800
    ori     r10, r10, 0x000F
    jal     check_eq

; =============================================================================
; Group 4 (Bit 3 = 0x0008): Scalar Fast Booth Multiply & MAC (mul, mac)
; =============================================================================
group4:
    addi    r8, r0, 0x0008

    addi    r1, r0, 7
    addi    r2, r0, 6
    mul     r9, r1, r2              ; 7 * 6 = 42
    addi    r10, r0, 42
    jal     check_eq

    ; MAC with negative*positive and negative*negative
    addi    r3, r0, 100
    addi    r1, r0, -7
    addi    r2, r0, 6
    mac     r3, r1, r2              ; 100 + (-42) = 58
    addi    r1, r0, -5
    addi    r2, r0, -4
    mac     r3, r1, r2              ; 58 + 20 = 78
    add     r9, r3, r0
    addi    r10, r0, 78
    jal     check_eq

    ; 32-bit overflow truncation (2^16 * 2^16 -> lo = 0)
    lui     r1, 0x0001
    lui     r2, 0x0001
    mul     r9, r1, r2
    addi    r10, r0, 0
    jal     check_eq

; =============================================================================
; Group 5 (Bit 4 = 0x0010): cmp & Conditional Moves (cmovz, cmovn, cmovg, cmovl)
; Note: cmovl triggers on (zero | sign), i.e., <= 0
; =============================================================================
group5:
    addi    r8, r0, 0x0010
    addi    r6, r0, 111             ; source value to conditionally move

    ; Case A: zero=1, sign=0 (10 == 10)
    addi    r1, r0, 10
    addi    r2, r0, 999
    addi    r3, r0, 999
    addi    r4, r0, 999
    addi    r5, r0, 999
    cmp     r1, r1
    cmovz   r2, r6                  ; taken -> 111
    cmovn   r3, r6                  ; not taken -> 999
    cmovg   r4, r6                  ; not taken -> 999
    cmovl   r5, r6                  ; taken (zero=1) -> 111

    add     r9, r2, r0
    addi    r10, r0, 111
    jal     check_eq
    add     r9, r3, r0
    addi    r10, r0, 999
    jal     check_eq
    add     r9, r4, r0
    addi    r10, r0, 999
    jal     check_eq
    add     r9, r5, r0
    addi    r10, r0, 111
    jal     check_eq

    ; Case B: zero=0, sign=0 (20 > 5)
    addi    r1, r0, 20
    addi    r2, r0, 5
    addi    r3, r0, 999
    addi    r4, r0, 999
    addi    r5, r0, 999
    addi    r7, r0, 999
    cmp     r1, r2
    cmovz   r3, r6                  ; not taken -> 999
    cmovn   r4, r6                  ; taken -> 111
    cmovg   r5, r6                  ; taken -> 111
    cmovl   r7, r6                  ; not taken -> 999

    add     r9, r3, r0
    addi    r10, r0, 999
    jal     check_eq
    add     r9, r4, r0
    addi    r10, r0, 111
    jal     check_eq
    add     r9, r5, r0
    addi    r10, r0, 111
    jal     check_eq
    add     r9, r7, r0
    addi    r10, r0, 999
    jal     check_eq

    ; Case C: zero=0, sign=1 (5 < 20)
    addi    r3, r0, 999
    addi    r4, r0, 999
    addi    r5, r0, 999
    addi    r7, r0, 999
    cmp     r2, r1
    cmovz   r3, r6                  ; not taken -> 999
    cmovn   r4, r6                  ; taken -> 111
    cmovg   r5, r6                  ; not taken -> 999
    cmovl   r7, r6                  ; taken -> 111

    add     r9, r3, r0
    addi    r10, r0, 999
    jal     check_eq
    add     r9, r4, r0
    addi    r10, r0, 111
    jal     check_eq
    add     r9, r5, r0
    addi    r10, r0, 999
    jal     check_eq
    add     r9, r7, r0
    addi    r10, r0, 111
    jal     check_eq

; =============================================================================
; Group 6 (Bit 5 = 0x0020): Branches (bz, bn, bg, bl) & decj loop
; =============================================================================
group6:
    addi    r8, r0, 0x0020

    ; --- Branch Case 1: equal (zero=1, sign=0) -> r3 expected 0x000F ---
    addi    r3, r0, 0
    addi    r1, r0, 10
    cmp     r1, r1

    bz      b1_bz_ok
    ori     r3, r3, 0x0010          ; error if bz missed
    j       b1_after_bz
b1_bz_ok:
    ori     r3, r3, 0x0001
b1_after_bz:
    bn      b1_bn_err
    ori     r3, r3, 0x0002
    j       b1_after_bn
b1_bn_err:
    ori     r3, r3, 0x0020
b1_after_bn:
    bg      b1_bg_err
    ori     r3, r3, 0x0004
    j       b1_after_bg
b1_bg_err:
    ori     r3, r3, 0x0040
b1_after_bg:
    bl      b1_bl_ok                ; bl taken on == (zero=1)
    ori     r3, r3, 0x0080
    j       b1_done
b1_bl_ok:
    ori     r3, r3, 0x0008
b1_done:
    add     r9, r3, r0
    addi    r10, r0, 0x000F
    jal     check_eq

    ; --- Branch Case 2: greater (zero=0, sign=0) -> r4 expected 0x000F ---
    addi    r4, r0, 0
    addi    r1, r0, 25
    addi    r2, r0, 10
    cmp     r1, r2

    bz      b2_bz_err
    ori     r4, r4, 0x0001
    j       b2_after_bz
b2_bz_err:
    ori     r4, r4, 0x0010
b2_after_bz:
    bn      b2_bn_ok
    ori     r4, r4, 0x0020
    j       b2_after_bn
b2_bn_ok:
    ori     r4, r4, 0x0002
b2_after_bn:
    bg      b2_bg_ok
    ori     r4, r4, 0x0040
    j       b2_after_bg
b2_bg_ok:
    ori     r4, r4, 0x0004
b2_after_bg:
    bl      b2_bl_err
    ori     r4, r4, 0x0008
    j       b2_done
b2_bl_err:
    ori     r4, r4, 0x0080
b2_done:
    add     r9, r4, r0
    addi    r10, r0, 0x000F
    jal     check_eq

    ; --- Branch Case 3: less (zero=0, sign=1) -> r5 expected 0x000F ---
    addi    r5, r0, 0
    addi    r1, r0, 10
    addi    r2, r0, 25
    cmp     r1, r2

    bz      b3_bz_err
    ori     r5, r5, 0x0001
    j       b3_after_bz
b3_bz_err:
    ori     r5, r5, 0x0010
b3_after_bz:
    bn      b3_bn_ok
    ori     r5, r5, 0x0020
    j       b3_after_bn
b3_bn_ok:
    ori     r5, r5, 0x0002
b3_after_bn:
    bg      b3_bg_err
    ori     r5, r5, 0x0004
    j       b3_after_bg
b3_bg_err:
    ori     r5, r5, 0x0040
b3_after_bg:
    bl      b3_bl_ok
    ori     r5, r5, 0x0080
    j       b3_done
b3_bl_ok:
    ori     r5, r5, 0x0008
b3_done:
    add     r9, r5, r0
    addi    r10, r0, 0x000F
    jal     check_eq

    ; --- decj countdown loop: sum 5 + 4 + 3 + 2 + 1 = 15 ---
    addi    r1, r0, 5
    addi    r2, r0, 0
decj_loop:
    add     r2, r2, r1
    decj    r1, decj_loop

    add     r9, r1, r0
    addi    r10, r0, 0
    jal     check_eq
    add     r9, r2, r0
    addi    r10, r0, 15
    jal     check_eq

    ; Verify addi also updates flags (addi to 0 triggers bz)
    addi    r1, r0, 5
    addi    r1, r1, -5              ; r1 = 0, zero flag must be set
    addi    r9, r0, 0
    bz      addi_flag_ok
    addi    r9, r0, 1
addi_flag_ok:
    addi    r10, r0, 0
    jal     check_eq

; =============================================================================
; Group 7 (Bit 6 = 0x0040): Control Flow (j, jal, jr + stack)
; =============================================================================
group7:
    addi    r8, r0, 0x0040

    ; Unconditional jump skip check
    addi    r1, r0, 77
    j       jump_skip_ok
    addi    r1, r0, 999             ; must be skipped
jump_skip_ok:
    add     r9, r1, r0
    addi    r10, r0, 77
    jal     check_eq

    ; Nested jal / stack save-restore / jr ra
    addi    r1, r0, 11
    addi    r2, r0, 22
    jal     sub_outer               ; returns r3 = (11 + 22) * 2 = 66

    add     r9, r3, r0
    addi    r10, r0, 66
    jal     check_eq

    ; Verify stack pointer returned cleanly to stack_top
    add     r9, sp, r0
    addi    r10, r0, stack_top
    jal     check_eq

; =============================================================================
; Group 8 (Bit 7 = 0x0080): Scalar Memory (lw, lwi, sw, swi, lb, lbi, sb, sbi)
; =============================================================================
group8:
    addi    r8, r0, 0x0080

    ; Word loads with and without auto-increment (+4)
    addi    r1, r0, word_arr
    lwi     r2, 0(r1)               ; 0x11223344, r1 += 4
    lwi     r3, 0(r1)               ; -15, r1 += 4
    lw      r4, 0(r1)               ; 0xAABBCCDD
    lw      r5, 4(r1)               ; 42

    add     r9, r1, r0
    addi    r10, r0, word_arr
    addi    r10, r10, 8
    jal     check_eq

    add     r9, r2, r0
    lui     r10, 0x1122
    ori     r10, r10, 0x3344
    jal     check_eq

    add     r9, r3, r0
    addi    r10, r0, -15
    jal     check_eq

    add     r9, r4, r0
    lui     r10, 0xAABB
    ori     r10, r10, 0xCCDD
    jal     check_eq

    add     r9, r5, r0
    addi    r10, r0, 42
    jal     check_eq

    ; Byte loads (lb/lbi zero-extend 8-bit values)
    addi    r1, r0, byte_arr
    lbi     r2, 0(r1)               ; 0x00000012, r1 += 1
    lbi     r3, 0(r1)               ; 0x000000AB, r1 += 1
    lb      r4, 1(r1)               ; 0x00000080 (byte_arr + 3)
    lb      r5, 3(r1)               ; 0x000000FF (byte_arr + 5)

    add     r9, r1, r0
    addi    r10, r0, byte_arr
    addi    r10, r10, 2
    jal     check_eq

    add     r9, r2, r0
    addi    r10, r0, 0x0012
    jal     check_eq
    add     r9, r3, r0
    addi    r10, r0, 0x00AB
    jal     check_eq
    add     r9, r4, r0
    addi    r10, r0, 0x0080
    jal     check_eq
    add     r9, r5, r0
    addi    r10, r0, 0x00FF
    jal     check_eq

    ; Stores (swi, sw, sbi, sb) into scratch_mem
    addi    r1, r0, scratch_mem
    lui     r2, 0xCAFE
    ori     r2, r2, 0xBABE
    swi     r2, 0(r1)               ; scratch_mem[0] = 0xCAFEBABE, r1 += 4
    addi    r3, r0, -77
    sw      r3, 0(r1)               ; scratch_mem[4] = -77
    sw      r0, 4(r1)               ; scratch_mem[8] = 0

    addi    r1, r1, 4               ; r1 = scratch_mem + 8
    addi    r4, r0, 0x44
    sbi     r4, 0(r1)               ; byte 0, r1 += 1
    addi    r4, r0, 0x33
    sbi     r4, 0(r1)               ; byte 1, r1 += 1
    addi    r4, r0, 0x22
    sb      r4, 0(r1)               ; byte 2
    addi    r4, r0, 0x11
    sb      r4, 1(r1)               ; byte 3

    add     r9, r1, r0
    addi    r10, r0, scratch_mem
    addi    r10, r10, 10
    jal     check_eq

    addi    r1, r0, scratch_mem
    lwi     r9, 0(r1)
    lui     r10, 0xCAFE
    ori     r10, r10, 0xBABE
    jal     check_eq

    lwi     r9, 0(r1)
    addi    r10, r0, -77
    jal     check_eq

    lw      r9, 0(r1)
    lui     r10, 0x1122
    ori     r10, r10, 0x3344
    jal     check_eq

; =============================================================================
; Group 9 (Bit 8 = 0x0100): Vector Load/Store, Splat, Add/Sub
;   Covers: splati, splat, lv, lvi, sv, svi, addv, subv, v0 writability
; =============================================================================
group9:
    addi    r8, r0, 0x0100

    ; Verify v0 writable + splati (pos & neg) + addv + subv + svi + sv
    splati  v0, 7                   ; {7, 7, 7, 7}
    splati  v1, -2                  ; {-2, -2, -2, -2}
    addv    v2, v0, v1              ; {5, 5, 5, 5}
    subv    v3, v0, v1              ; {9, 9, 9, 9}

    addi    r1, r0, scratch_vec
    svi     v2, 0(r1)               ; scratch_vec + 0, r1 += 16
    sv      v3, 0(r1)               ; scratch_vec + 16

    add     r9, r1, r0
    addi    r10, r0, scratch_vec
    addi    r10, r10, 16
    jal     check_eq

    lw      r9, scratch_vec(r0)
    addi    r10, r0, 5
    jal     check_eq
    lw      r9, 0(r1)               ; lane 0 of v3
    addi    r10, r0, 9
    jal     check_eq
    lw      r9, 12(r1)              ; lane 3 of v3
    addi    r10, r0, 9
    jal     check_eq

    ; splat from scalar register
    addi    r2, r0, 12
    splat   v0, r2
    reds    r9, v0                  ; 12 * 4 = 48
    addi    r10, r0, 48
    jal     check_eq

    ; lvi & lv on distinct 4-lane vectors (vec_a + vec_b, vec_a - vec_b)
    addi    r1, r0, vec_a
    lvi     v0, 0(r1)               ; v0 = {10, -20, 30, -40}, r1 = vec_b
    lv      v1, 0(r1)               ; v1 = {1, 2, 3, 4}

    add     r9, r1, r0
    addi    r10, r0, vec_b
    jal     check_eq

    addv    v2, v0, v1              ; {11, -18, 33, -36}
    subv    v3, v0, v1              ; {9, -22, 27, -44}

    addi    r1, r0, scratch_vec
    svi     v2, 0(r1)
    sv      v3, 0(r1)

    ; Verify every lane of addv & subv
    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; 11
    addi    r10, r0, 11
    jal     check_eq
    lwi     r9, 0(r1)               ; -18
    addi    r10, r0, -18
    jal     check_eq
    lwi     r9, 0(r1)               ; 33
    addi    r10, r0, 33
    jal     check_eq
    lwi     r9, 0(r1)               ; -36
    addi    r10, r0, -36
    jal     check_eq

    lwi     r9, 0(r1)               ; 9
    addi    r10, r0, 9
    jal     check_eq
    lwi     r9, 0(r1)               ; -22
    addi    r10, r0, -22
    jal     check_eq
    lwi     r9, 0(r1)               ; 27
    addi    r10, r0, 27
    jal     check_eq
    lw      r9, 0(r1)               ; -44
    addi    r10, r0, -44
    jal     check_eq

; =============================================================================
; Group 10 (Bit 9 = 0x0200): SIMD Logic & Reductions
;   Covers: andv, orv, xorv, norv, reds, reda, redo, redx
; =============================================================================
group10:
    addi    r8, r0, 0x0200

    ; Reductions on vec_logic
    addi    r1, r0, vec_logic
    lv      v0, 0(r1)

    reda    r9, v0                  ; 0x0000000F
    addi    r10, r0, 0x000F
    jal     check_eq

    redo    r9, v0                  ; 0xFFFFFF0F
    lui     r10, 0xFFFF
    ori     r10, r10, 0xFF0F
    jal     check_eq

    redx    r9, v0                  ; 0x0F0F0F00
    lui     r10, 0x0F0F
    ori     r10, r10, 0x0F00
    jal     check_eq

    lv      v1, vec_a(r0)
    reds    r9, v1                  ; 10 - 20 + 30 - 40 = -20
    addi    r10, r0, -20
    jal     check_eq

    ; Elementwise vector logic: {1, 2, 3, 4} op {6, 6, 6, 6}
    lv      v0, vec_b(r0)
    splati  v1, 6

    andv    v2, v0, v1              ; {0, 2, 2, 4} -> sum = 8
    reds    r9, v2
    addi    r10, r0, 8
    jal     check_eq

    orv     v2, v0, v1              ; {7, 6, 7, 6} -> sum = 26
    reds    r9, v2
    addi    r10, r0, 26
    jal     check_eq

    xorv    v2, v0, v1              ; {7, 4, 5, 2} -> sum = 18
    reds    r9, v2
    addi    r10, r0, 18
    jal     check_eq

    norv    v2, v0, v1              ; {-8, -7, -8, -7} -> sum = -30, reda = -8
    reds    r9, v2
    addi    r10, r0, -30
    jal     check_eq

    reda    r9, v2
    addi    r10, r0, -8
    jal     check_eq

; =============================================================================
; Group 11 (Bit 10 = 0x0400): SIMD Fast Booth Multiply & MAC (mulv, macv)
; =============================================================================
group11:
    addi    r8, r0, 0x0400

    addi    r1, r0, vec_a
    lvi     v0, 0(r1)               ; {10, -20, 30, -40}
    lvi     v1, 0(r1)               ; {1, 2, 3, 4}
    lv      v2, 0(r1)               ; {100, 200, 300, 400}

    mulv    v3, v0, v1              ; {10, -40, 90, -160}
    macv    v2, v0, v1              ; {110, 160, 390, 240}

    reds    r9, v3                  ; dot product = -100
    addi    r10, r0, -100
    jal     check_eq

    reds    r9, v2                  ; 110 + 160 + 390 + 240 = 900
    addi    r10, r0, 900
    jal     check_eq

    ; Store and check individual lanes of mulv & macv
    addi    r1, r0, scratch_vec
    svi     v3, 0(r1)
    sv      v2, 0(r1)

    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; 10
    addi    r10, r0, 10
    jal     check_eq
    lwi     r9, 0(r1)               ; -40
    addi    r10, r0, -40
    jal     check_eq
    lwi     r9, 0(r1)               ; 90
    addi    r10, r0, 90
    jal     check_eq
    lwi     r9, 0(r1)               ; -160
    addi    r10, r0, -160
    jal     check_eq

    lwi     r9, 0(r1)               ; 110
    addi    r10, r0, 110
    jal     check_eq
    lwi     r9, 0(r1)               ; 160
    addi    r10, r0, 160
    jal     check_eq
    lwi     r9, 0(r1)               ; 390
    addi    r10, r0, 390
    jal     check_eq
    lw      r9, 0(r1)               ; 240
    addi    r10, r0, 240
    jal     check_eq

; =============================================================================
; Group 12 (Bit 11 = 0x0800): SIMD Vector Align (valign, shamt = 0..3)
; =============================================================================
group12:
    addi    r8, r0, 0x0800

    addi    r1, r0, vec_a
    lvi     v0, 0(r1)               ; {10, -20, 30, -40}
    lv      v1, 0(r1)               ; {1, 2, 3, 4}

    ; shamt = 0 -> {10, -20, 30, -40}
    valign  v2, v0, v1, 0
    sv      v2, scratch_vec(r0)
    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; 10
    addi    r10, r0, 10
    jal     check_eq
    lwi     r9, 0(r1)               ; -20
    addi    r10, r0, -20
    jal     check_eq
    lwi     r9, 0(r1)               ; 30
    addi    r10, r0, 30
    jal     check_eq
    lw      r9, 0(r1)               ; -40
    addi    r10, r0, -40
    jal     check_eq

    ; shamt = 1 -> {-20, 30, -40, 1}
    valign  v2, v0, v1, 1
    sv      v2, scratch_vec(r0)
    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; -20
    addi    r10, r0, -20
    jal     check_eq
    lwi     r9, 0(r1)               ; 30
    addi    r10, r0, 30
    jal     check_eq
    lwi     r9, 0(r1)               ; -40
    addi    r10, r0, -40
    jal     check_eq
    lw      r9, 0(r1)               ; 1
    addi    r10, r0, 1
    jal     check_eq

    ; shamt = 2 -> {30, -40, 1, 2}
    valign  v2, v0, v1, 2
    sv      v2, scratch_vec(r0)
    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; 30
    addi    r10, r0, 30
    jal     check_eq
    lwi     r9, 0(r1)               ; -40
    addi    r10, r0, -40
    jal     check_eq
    lwi     r9, 0(r1)               ; 1
    addi    r10, r0, 1
    jal     check_eq
    lw      r9, 0(r1)               ; 2
    addi    r10, r0, 2
    jal     check_eq

    ; shamt = 3 -> {-40, 1, 2, 3}
    valign  v2, v0, v1, 3
    sv      v2, scratch_vec(r0)
    addi    r1, r0, scratch_vec
    lwi     r9, 0(r1)               ; -40
    addi    r10, r0, -40
    jal     check_eq
    lwi     r9, 0(r1)               ; 1
    addi    r10, r0, 1
    jal     check_eq
    lwi     r9, 0(r1)               ; 2
    addi    r10, r0, 2
    jal     check_eq
    lw      r9, 0(r1)               ; 3
    addi    r10, r0, 3
    jal     check_eq

    ; In-place destination alias (vd == vs): {30, -40, 1, 2} -> sum = -7
    valign  v0, v0, v1, 2
    reds    r9, v0
    addi    r10, r0, -7
    jal     check_eq

; =============================================================================
; Finalize status in data memory & Halt
; =============================================================================
finalize:
    cmp     r12, r0
    bz      all_passed
    lui     r1, 0xBAD0
    ori     r1, r1, 0xDEAD
    j       write_status
all_passed:
    lui     r1, 0x600D
    ori     r1, r1, 0x600D
write_status:
    addi    r2, r0, test_status
    swi     r1, 0(r2)               ; test_status[0] = magic
    swi     r12, 0(r2)              ; test_status[4] = fail_mask (0 on pass)
    sw      r14, 0(r2)              ; test_status[8] = pass_count
    halt

; =============================================================================
; Helper Subroutines
; =============================================================================
; check_eq: compares r9 (actual) vs r10 (expected).
;           Increments r14 on match, sets bitmask r8 in r12 on mismatch.
check_eq:
    cmp     r9, r10
    bz      check_eq_pass
    or      r12, r12, r8
    jr      ra
check_eq_pass:
    addi    r14, r14, 1
    jr      ra

; Nested subroutine test for jal / sp / jr
sub_outer:
    addi    sp, sp, -4
    sw      ra, 0(sp)
    jal     sub_inner
    add     r3, r3, r3
    lw      ra, 0(sp)
    addi    sp, sp, 4
    jr      ra

sub_inner:
    add     r3, r1, r2
    jr      ra
