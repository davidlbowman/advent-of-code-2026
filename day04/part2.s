# Advent of Code 2026 - Day 4, Part 2
# All lines joined into one string: the smallest period consistent with its known
# symbols. Compare the string with itself p further on, 32 symbols at a time; almost
# every wrong p dies in the first block or two. A p that survives is then checked at
# every multiple.
.include "lib.inc"

.section .rodata
.balign 32
newline: .fill 32, 1, 10
unknown: .fill 32, 1, '?'

BEGIN
    cmp byte ptr [rsi + rbp - 1], 10
    je  1f
    mov byte ptr [rsi + rbp], 10
    inc rbp
1:  vmovdqa ymm8, [rip + newline]
    vmovdqa ymm9, [rip + unknown]
    # ---- join lines in place; writing starts 64 bytes early so that 8-byte
    #      copies never reach text that is still to be read ----
    mov rdi, rsi                     # block
    add rbp, rsi                     # end
    lea r8, [rsi - 64]               # write cursor
    mov r12, r8                      # string start
.balign 32
block:
    vpcmpeqb ymm0, ymm8, [rdi]
    vpcmpeqb ymm1, ymm8, [rdi + 32]
    vpmovmskb ebx, ymm0
    vpmovmskb eax, ymm1
    shl rax, 32
    or  rbx, rax
    jz  block_next
line:
    tzcnt rcx, rbx
    add rcx, rdi                     # newline
    mov rdx, rcx
    sub rdx, rsi                     # length
    mov rax, [rsi]
    mov [r8], rax
    cmp rdx, 8
    ja  long_line
line_done:
    add r8, rdx
    lea rsi, [rcx + 1]
    blsr rbx, rbx
    jnz line
block_next:
    add rdi, 64
    cmp rdi, rbp
    jb  block

    # ---- r13 = length; pad with unknowns ----
    mov r13, r8
    sub r13, r12
    xor eax, eax
    test r13, r13
    jz  print_u64
    vmovdqu [r8], ymm9
    vmovdqu [r8 + 32], ymm9
    xor r14d, r14d                   # p
.balign 32
next_period:
    inc r14
    mov r15, r14                     # multiple of p
multiple:
    lea rsi, [r12 + r15]
    cmp rsi, r8
    jae found
    mov rdi, r12
.balign 16
compare:
    vmovdqu ymm0, [rdi]
    vmovdqu ymm1, [rsi]
    vpcmpeqb ymm2, ymm0, ymm1
    vpminub ymm0, ymm0, ymm1         # '?' sorts below every letter
    vpcmpeqb ymm0, ymm0, ymm9
    vpor ymm0, ymm0, ymm2
    vpmovmskb eax, ymm0
    cmp eax, -1
    jne next_period
    add rdi, 32
    add rsi, 32
    cmp rsi, r8
    jb  compare
    add r15, r14
    jmp multiple
found:
    mov rax, r14
    jmp print_u64

long_line:
    mov r9d, 8
1:  mov rax, [rsi + r9]
    mov [r8 + r9], rax
    add r9, 8
    cmp r9, rdx
    jb  1b
    jmp line_done
