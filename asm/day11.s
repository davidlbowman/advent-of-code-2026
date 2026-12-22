# Advent of Code 2026 - Day 11
#
# Instruction parsing shared by both parts. Every line is one of
#     acc = acc + X [if acc < Y]          acc = X - acc [if acc > Y]
.include "lib.inc"

.equ MAXI, 4000                      # instructions

.section .rodata
.balign 16
align16: .fill 16, 1, 0x80           # pshufb control: right-align \len digits
         .byte 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
ascii0:  .fill 16, 1, '0'
nine:    .fill 16, 1, 9
tens:    .rept 8
         .byte 10, 1
         .endr
hundreds: .rept 4
         .word 100, 1
         .endr
tenk:    .rept 4
         .word 10000, 1
         .endr

# signed number of up to 16 digits at rsi -> \out; rsi past it. Clobbers rcx, rdx, xmm0-1
.macro INT64 out
    xor edx, edx
    cmp byte ptr [rsi], '-'
    sete dl
    add rsi, rdx
    neg rdx                          # -1 if negative
    vmovdqu xmm0, [rsi]
    vpsubb xmm0, xmm0, [rip + ascii0]
    vpminub xmm1, xmm0, [rip + nine]
    vpcmpeqb xmm1, xmm1, xmm0
    vpmovmskb ecx, xmm1
    not ecx
    tzcnt ecx, ecx                   # digits (16 at most)
    add rsi, rcx
    lea \out, [rip + align16]
    vpshufb xmm0, xmm0, [\out + rcx]
    vpmaddubsw xmm0, xmm0, [rip + tens]
    vpmaddwd xmm0, xmm0, [rip + hundreds]
    vpackusdw xmm0, xmm0, xmm0
    vpmaddwd xmm0, xmm0, [rip + tenk]
    vmovq \out, xmm0                 # low dword: upper 8 digits
    mov ecx, \out\()d
    shr \out, 32
    imul rcx, rcx, 100000000
    add \out, rcx
    xor \out, rdx
    sub \out, rdx
.endm

# One line at rsi: r12 = X, r13 = Y, r8d = 1 for "X - acc", r9b = '<', '>' or 0.
# rsi moves to the next line.
.macro INSTRUCTION
    xor r8d, r8d
    cmp byte ptr [rsi + 6], 'a'
    setne r8b
    lea rcx, [rsi + 12]              # "acc = acc + X"
    add rsi, 6                       # "acc = X - acc"
    test r8d, r8d
    cmovz rsi, rcx
    INT64 r12
    lea rsi, [rsi + r8 * 2]
    lea rsi, [rsi + r8 * 4]          # " - acc"
    xor r9d, r9d
    xor r13d, r13d
    cmp byte ptr [rsi], ' '
    jne 91f
    movzx r9d, byte ptr [rsi + 8]    # " if acc < Y"
    add rsi, 10
    INT64 r13
91: inc rsi
.endm

.if PART == 1
# Part 1: run the program once from 2026.
# Parsing and running are interleaved; whether a condition holds is never branched on.

BEGIN
    lea rbp, [rsi + rbp]             # end
    mov r14d, 2026                   # acc
.balign 32
line:
    cmp rsi, rbp
    jae done
    INSTRUCTION
    mov rax, r14                     # (acc ^ -s) + s = acc or -acc
    neg r8
    xor rax, r8
    sub rax, r8
    add rax, r12                     # value if the condition holds
    cmp r9d, '<'
    je  less
    test r9d, r9d
    cmovz r13, r14                   # no condition: make "acc > Y" true
    setz cl
    movzx ecx, cl
    sub r13, rcx
    cmp r14, r13
    cmovg r14, rax
    jmp line
less:
    cmp r14, r13
    cmovl r14, rax
    jmp line
done:
    mov rax, r14
    jmp print_i64

.else
# Part 2: how many starting values end at 2026.
# Working back from 2026, the set of values that still reach it is a sorted list of
# intervals, but it grows to 65,000 of them. Working forward, the number line is cut
# into pieces that each move rigidly, and those also multiply. So meet in the middle:
# always advance the shorter list, then count how much of each forward piece lands in
# the backward set. Both lists stay at a few hundred entries.
#
# Under a condition such as acc < Y, the new backward set is one part entirely below Y
# and one entirely above it, each already in order, so a step is two copies.

.equ MAXV, 1 << 16                   # intervals per list
.equ WIDE,  1 << 60                   # stands in for infinity
.equ BIAS, 0                         # forward pieces cost 2^BIAS times as much

# instruction: +0 X, +8 Y, +16 kind (0 add, 1 subtract), +20 condition
.bss
.balign 64
prog:   .skip MAXI * 32
.balign 4096
pieces: .skip MAXV * 16              # forward: where each piece is now
.balign 4096
        .skip 16
setA:   .skip MAXV * 16              # backward: current set
.balign 4096
        .skip 16
setB:   .skip MAXV * 16

BEGIN
    lea rbp, [rsi + rbp]
    lea rbx, [rip + prog]
    mov r15, rbx                     # r15 = first instruction not yet applied
    lea r14, [rbx + MAXI * 32]
line:
    cmp rsi, rbp
    jae parsed
    cmp rbx, r14
    jae too_big
    INSTRUCTION
    mov [rbx], r12
    mov [rbx + 8], r13
    mov [rbx + 16], r8d
    mov [rbx + 20], r9d
    add rbx, 32
    jmp line

parsed:                              # rbx = one past the last instruction not applied
    lea r14, [rip + pieces]
    mov rax, -WIDE
    mov [r14], rax
    neg rax
    mov [r14 + 8], rax
    mov r13d, 1                      # pieces
    lea r12, [rip + setA]
    mov qword ptr [r12], 2026
    mov qword ptr [r12 + 8], 2026
    mov ebp, 1                       # intervals
    lea r11, [rip + setB]

step:
    cmp r15, rbx
    jae meet
    cmp r13d, MAXV / 2
    jae too_big
    cmp ebp, MAXV - 2
    jae too_big
    mov eax, r13d
    shl eax, BIAS
    cmp eax, ebp
    ja  backward

    # ---- forward: move the pieces that meet the condition, split one that straddles ----
    mov r8, [r15]                    # X
    mov r9, [r15 + 8]                # Y
    mov r10d, [r15 + 16]
    mov eax, [r15 + 20]
    add r15, 32
    neg r10                          # -1 to negate, 0 not to
    sub r8, r10                      # x -> (x ^ r10) + r8
    # moved: values in [rcx, rdx]
    mov rcx, -2 * WIDE
    mov rdx, 2 * WIDE
    lea rdi, [r9 - 1]
    cmp eax, '<'
    cmove rdx, rdi
    lea rdi, [r9 + 1]
    cmp eax, '>'
    cmove rcx, rdi
    mov esi, r13d                    # pieces before this step
    mov rdi, r14
forward_piece:
    mov rax, [rdi]
    mov r9, [rdi + 8]
    cmp rax, rcx
    jge 1f
    cmp r9, rcx
    jl  piece_next                   # untouched
    mov r9, r13                      # straddles the lower end: keep [lo, rcx - 1]
    shl r9, 4
    inc r13d
    mov [r14 + r9], rax
    lea rax, [rcx - 1]
    mov [r14 + r9 + 8], rax
    mov rax, rcx
    mov r9, [rdi + 8]
1:  cmp r9, rdx
    jle 2f
    cmp rax, rdx
    jg  piece_next
    push rax                         # straddles the upper end: keep [rdx + 1, hi]
    mov rax, r13
    shl rax, 4
    inc r13d
    mov [r14 + rax + 8], r9
    lea r9, [rdx + 1]
    mov [r14 + rax], r9
    pop rax
    mov r9, rdx
2:  xor rax, r10
    xor r9, r10
    add rax, r8
    add r9, r8
    cmp rax, r9                      # negating swaps the ends
    mov r11, rax
    cmovg rax, r9
    cmovg r9, r11
    mov [rdi], rax
    mov [rdi + 8], r9
piece_next:
    add rdi, 16
    dec esi
    jnz forward_piece
    lea r11, [rip + setA]            # restore the spare set
    cmp r11, r12
    lea rax, [rip + setB]
    cmove r11, rax
    jmp step

    # ---- backward: r12 / ebp = set, r11 = spare ----
    # Preimages of [a, b]: [a - X, b - X], or [X - b, X - a] taken in reverse order.
backward:
    sub rbx, 32
    mov r8, [rbx]                    # X
    mov r9, [rbx + 8]                # Y
    mov ecx, [rbx + 16]
    mov eax, [rbx + 20]
    mov edx, ebp
    shl rdx, 4
    add rdx, r12                     # set end
    mov rdi, r11                     # output
    test ecx, ecx
    jnz 3f
    neg r8
    mov r10, r12                     # first interval in preimage order
    mov esi, 16                      # step
    jmp 4f
3:  inc r8                           # X - v = ~v + X + 1
    lea r10, [rdx - 16]
    mov rsi, -16
4:  neg rcx                          # xor mask
    vmovq xmm2, r8
    vpunpcklqdq xmm2, xmm2, xmm2
    vmovq xmm3, rcx
    vpunpcklqdq xmm3, xmm3, xmm3
    cmp eax, '<'
    je  below
    cmp eax, '>'
    je  above

    mov eax, ebp                     # unconditional: everything moves
5:  vmovdqu xmm0, [r10]
    vpxor xmm0, xmm0, xmm3
    vpaddq xmm0, xmm0, xmm2
    test ecx, ecx
    jz  6f
    vpshufd xmm0, xmm0, 0x4e
6:  vmovdqu [rdi], xmm0
    add r10, rsi
    add rdi, 16
    dec eax
    jnz 5b
    jmp backward_done

.macro MOVED                         # preimage of [r10] -> xmm0, advance
    vmovdqu xmm0, [r10]
    vpxor xmm0, xmm0, xmm3
    vpaddq xmm0, xmm0, xmm2
    test ecx, ecx
    jz  93f
    vpshufd xmm0, xmm0, 0x4e
93: add r10, rsi
.endm

below:                               # preimages below Y, then the set from Y up
    mov eax, ebp
7:  MOVED
    vmovdqu [rdi], xmm0
    cmp [rdi], r9
    jge 8f
    add rdi, 16
    dec eax
    jnz 7b
8:  cmp rdi, r11
    je  9f
    lea rax, [r9 - 1]                # clip the last one
    cmp [rdi - 8], rax
    jle 9f
    mov [rdi - 8], rax
9:  mov r10, r12                     # skip intervals that end before Y
10: cmp r10, rdx
    jae backward_done
    cmp [r10 + 8], r9
    jge 11f
    add r10, 16
    jmp 10b
11: vmovdqu xmm0, [r10]
    vmovdqu [rdi], xmm0
    cmp [rdi], r9
    jge 12f
    mov [rdi], r9
12: jmp join_copy

above:                               # the set up to Y, then preimages above it
    mov r8, r12
13: vmovdqu xmm0, [r8]
    vmovdqu [rdi], xmm0
    cmp [rdi], r9
    jg  14f
    add rdi, 16
    add r8, 16
    cmp r8, rdx
    jb  13b
14: cmp rdi, r11
    je  15f
    cmp [rdi - 8], r9
    jle 15f
    mov [rdi - 8], r9
15: inc r9                           # from here on: at least Y + 1
    mov eax, ebp
16: MOVED                            # skip preimages that end before that
    vmovdqu [rdi], xmm0
    cmp [rdi + 8], r9
    jge 17f
    dec eax
    jnz 16b
    jmp backward_done
17: cmp [rdi], r9
    jge 18f
    mov [rdi], r9
18: cmp rdi, r11                     # touching the previous interval: fuse them
    je  19f
    mov r8, [rdi - 8]
    inc r8
    cmp r8, [rdi]
    jne 19f
    mov r8, [rdi + 8]
    mov [rdi - 8], r8
    sub rdi, 16
19: add rdi, 16
    dec eax
    jz  backward_done
20: MOVED
    vmovdqu [rdi], xmm0
    add rdi, 16
    dec eax
    jnz 20b
    jmp backward_done

join_copy:                           # [rdi] holds the first of the upper part
    cmp rdi, r11
    je  21f
    mov r8, [rdi - 8]
    inc r8
    cmp r8, [rdi]
    jne 21f
    mov r8, [rdi + 8]
    mov [rdi - 8], r8
    sub rdi, 16
21: add rdi, 16
    add r10, 16
    cmp r10, rdx
    jae backward_done
    vmovdqu xmm0, [r10]
    vmovdqu [rdi], xmm0
    jmp 21b

backward_done:
    sub rdi, r11
    shr edi, 4
    mov ebp, edi
    xor eax, eax
    test ebp, ebp
    jz  print_u64                    # nothing reaches 2026
    xchg r11, r12
    jmp step

    # ---- count: r13 pieces against the set ----
meet:
    # spare[k] = (end of interval k, values in earlier intervals); entry -1 is an
    # empty interval below everything
    mov rax, -4 * WIDE
    mov [r12 - 16], rax
    dec rax
    mov [r11 - 16], rax
    mov qword ptr [r11 - 8], 0
    xor ecx, ecx
    xor eax, eax                     # values so far
22: mov rdx, [r12 + rcx + 8]
    mov [r11 + rcx], rdx
    mov [r11 + rcx + 8], rax
    sub rdx, [r12 + rcx]
    lea rax, [rax + rdx + 1]
    add rcx, 16
    mov edx, ebp
    shl edx, 4
    cmp ecx, edx
    jb  22b
    sub r11, r12                     # spare entry = set entry + r11
    xor eax, eax                     # answer

.macro COUNT_UP_TO x                 # rdx = values in the set that are <= \x
    lea rsi, [r12 - 16]
    lea edi, [rbp + 1]
94: mov ecx, edi                     # last entry starting at or before \x
    shr ecx, 1
    jz  95f
    sub edi, ecx
    shl ecx, 4
    add rcx, rsi
    cmp [rcx], \x
    cmovle rsi, rcx
    jmp 94b
95: mov rdx, [rsi + r11]
    cmp rdx, \x
    cmovg rdx, \x
    sub rdx, [rsi]
    inc rdx
    add rdx, [rsi + r11 + 8]
.endm

23: mov r8, [r14]
    mov r9, [r14 + 8]
    dec r8
    COUNT_UP_TO r9
    add rax, rdx
    COUNT_UP_TO r8
    sub rax, rdx
    add r14, 16
    dec r13d
    jnz 23b
    jmp print_u64

.endif
