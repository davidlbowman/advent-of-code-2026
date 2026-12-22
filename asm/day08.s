# Advent of Code 2026 - Day 8
# Part 1: a slice of the grown password string.
# Part 2: the same slice, 1e14 letters further on.
#
# Step N appends letters 2N-1 down to N, so its block starts at L + N(N-1)/2 for a
# seed of length L, and offset i in the block copies position 2N-2-i. Follow each
# wanted position back to the seed; every hop takes about a square root, so even
# 1e14 needs only a handful. N comes from a floating-point square root, corrected
# by one where rounding pushed it over.
.include "lib.inc"

# added to the start position
.if PART == 1
.equ SHIFT, 0
.else
.equ SHIFT, 100000000000000
.endif

.section .rodata
.balign 8
eighth: .double 0.125
half:   .double 0.5

BEGIN
1:  lodsb                            # seed: the word after the first ':'
    test al, al
    jz  bad_input
    cmp al, ':'
    jne 1b
2:  cmp byte ptr [rsi], ' '
    jne 3f
    inc rsi
    jmp 2b
3:  mov r12, rsi                     # r12 = seed
4:  cmp byte ptr [rsi], 'A'
    jb  5f
    inc rsi
    jmp 4b
5:  mov r13, rsi
    sub r13, r12                     # r13 = its length
    jz  bad_input
    call number
    mov r14, rax                     # start, counted from 1
    call number
    mov r15, rax                     # letters wanted
    test r14, r14
    jz  bad_input
    test r15, r15
    jz  bad_input
    cmp r15, BUFSZ - 8192
    ja  too_big
    mov rax, SHIFT
    lea r14, [r14 + rax - 1]
    mov rax, 1 << 50                 # doubles stay exact well past this
    cmp r14, rax
    ja  too_big
    vmovsd xmm3, [rip + eighth]
    vmovsd xmm4, [rip + half]
    lea r8, [rsi + 64]               # output, after the input
    xor r9d, r9d
letter:
    lea rax, [r14 + r9]              # position
hop:
    mov rcx, rax
    sub rcx, r13                     # q = position - L
    jb  in_seed
    vxorpd xmm0, xmm0, xmm0
    vcvtsi2sd xmm0, xmm0, rcx        # N = floor(1/2 + sqrt(2q + 1/4))
    vaddsd xmm0, xmm0, xmm0
    vaddsd xmm0, xmm0, xmm3
    vaddsd xmm0, xmm0, xmm3
    vsqrtsd xmm0, xmm0, xmm0
    vaddsd xmm0, xmm0, xmm4
    vcvttsd2si rdx, xmm0
    lea rax, [rdx - 1]
    imul rax, rdx
    shr rax, 1                       # block start, relative to L
    cmp rcx, rax
    jae 6f
    dec rdx
    sub rax, rdx
6:  sub rcx, rax                     # i
    lea rax, [rdx + rdx - 2]
    sub rax, rcx
    jmp hop
in_seed:
    mov al, [r12 + rax]
    mov [r8 + r9], al
    inc r9
    cmp r9, r15
    jb  letter
    mov byte ptr [r8 + r9], 10
    mov rsi, r8
    lea rdx, [r15 + 1]
    jmp print_buf

# next number at or after rsi -> rax
number:
    movzx eax, byte ptr [rsi]
    test eax, eax
    jz  bad_input
    inc rsi
    sub eax, '0'
    cmp eax, 9
    ja  number
7:  movzx ecx, byte ptr [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja  8f
    lea rax, [rax + rax * 4]
    lea rax, [rcx + rax * 2]
    inc rsi
    jmp 7b
8:  ret
