# Advent of Code 2026 - Day 2, Part 2
# Greedy uses up a whole color (6 steps each) before stepping back to the next
# color that is left (one step short of 6 per color stepped back). So the total is
# 6 * instructions minus how far back from red the last color used lies:
# v 1, b 2, g 3, y 4, o 5. No simulation needed.
.include "lib.inc"

.section .rodata
.balign 32
# steps back from red, indexed by (low nibble - high nibble) & 15 of the letter
back:   .rept 2
    .byte 0, 3, 4, 0, 0, 0, 0, 0, 0, 5, 0, 0, 2, 0, 0, 1
.endr
keep:   .fill 32, 1, 0xff
        .fill 32, 1, 0
nibble: .fill 32, 1, 15

BEGIN
1:  cmp byte ptr [rsi + rbp - 1], 'a'
    jae 2f
    dec rbp
    jg  1b
    jmp bad_input
2:  lea rbx, [rbp + rbp * 2]
    add rbx, rbx                        # 6 * instructions
    vmovdqa ymm7, [rip + back]
    vmovdqa ymm6, [rip + nibble]
    vpxor xmm2, xmm2, xmm2              # furthest back so far
.balign 32
3:  vmovdqu ymm0, [rsi]
    vpsrlw ymm1, ymm0, 4
    vpand ymm1, ymm1, ymm6
    vpsubb ymm0, ymm0, ymm1
    vpand ymm0, ymm0, ymm6
    vpshufb ymm0, ymm7, ymm0
    sub rbp, 32
    jle 4f
    vpmaxub ymm2, ymm2, ymm0
    add rsi, 32
    jmp 3b
4:  lea rax, [rip + keep]
    neg rbp
    vpand ymm0, ymm0, [rax + rbp]
    vpmaxub ymm2, ymm2, ymm0
    mov eax, 5                          # largest value present
5:  vmovd xmm1, eax
    vpbroadcastb ymm1, xmm1
    vpcmpeqb ymm1, ymm1, ymm2
    vptest ymm1, ymm1
    jnz 6f
    dec eax
    jnz 5b
6:  sub rbx, rax
    mov rax, rbx
    jmp print_u64
