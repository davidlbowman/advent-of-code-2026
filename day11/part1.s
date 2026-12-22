# Advent of Code 2026 - Day 11, Part 1: run the program once from 2026.
# Parsing and running are interleaved; whether a condition holds is never branched on.
.include "day11/program.inc"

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
