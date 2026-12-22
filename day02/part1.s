# Advent of Code 2026 - Day 2, Part 1
# Waypoints repeat r o y g b v. Each instruction moves (target - current) mod 6
# steps, with 0 counting as a full lap of 6. Consecutive letters are independent
# pairs, so 32 are handled at once by comparing the text with itself shifted by one.
.include "lib.inc"

.section .rodata
.balign 32
# position in the cycle, indexed by (low nibble - high nibble) & 15 of the letter
position: .rept 2
    .byte 0, 3, 2, 0, 0, 0, 0, 0, 0, 1, 0, 0, 4, 0, 0, 5
.endr
keep:   .fill 32, 1, 0xff
        .fill 32, 1, 0
nibble: .fill 32, 1, 15
six:    .fill 32, 1, 6
one:    .fill 32, 1, 1

.macro CYCLE reg, tmp
    vpsrlw \tmp, \reg, 4
    vpand \tmp, \tmp, ymm6
    vpsubb \reg, \reg, \tmp
    vpand \reg, \reg, ymm6
    vpshufb \reg, ymm7, \reg
.endm

BEGIN
1:  cmp byte ptr [rsi + rbp - 1], 'a'   # drop the trailing newline
    jae 2f
    dec rbp
    jg  1b
    jmp bad_input
2:  mov byte ptr [rsi - 1], 'r'         # start on red
    vmovdqa ymm7, [rip + position]
    vmovdqa ymm6, [rip + nibble]
    vmovdqa ymm5, [rip + six]
    vmovdqa ymm4, [rip + one]
    vpxor xmm3, xmm3, xmm3
    vpxor xmm2, xmm2, xmm2              # total
.balign 32
3:  vmovdqu ymm0, [rsi]
    vmovdqu ymm1, [rsi - 1]
    CYCLE ymm0, ymm8
    CYCLE ymm1, ymm8
    vpsubb ymm0, ymm0, ymm1
    vpcmpgtb ymm1, ymm4, ymm0           # distance <= 0: wrap
    vpand ymm1, ymm1, ymm5
    vpaddb ymm0, ymm0, ymm1
    sub rbp, 32
    jle 4f
    vpsadbw ymm0, ymm0, ymm3
    vpaddq ymm2, ymm2, ymm0
    add rsi, 32
    jmp 3b
4:  lea rax, [rip + keep]               # last block: only the first rbp + 32 bytes
    neg rbp
    vpand ymm0, ymm0, [rax + rbp]
    vpsadbw ymm0, ymm0, ymm3
    vpaddq ymm2, ymm2, ymm0
    vextracti128 xmm0, ymm2, 1
    vpaddq xmm0, xmm0, xmm2
    vpunpckhqdq xmm1, xmm0, xmm0
    vpaddq xmm0, xmm0, xmm1
    vmovq rax, xmm0
    jmp print_u64
