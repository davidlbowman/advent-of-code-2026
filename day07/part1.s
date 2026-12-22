# Advent of Code 2026 - Day 7, Part 1: position of SHOVEL.
# Positions are resolved while parsing. A line that needs a location not known yet is
# hung on that location's waiting list and picked up when it becomes known, so every
# line is looked at once or twice, and reading stops as soon as SHOVEL is placed.
.include "day07/names.inc"

# node: +0 key, +4 x, +8 y, +12 waiting rule (word), +14 known (word)
# rule: +0 target, +2 other location, +4 next waiting, +6 kind (words), +8 dx, +12 dy
.equ X, 4
.equ Y, 8
.equ WAIT, 12
.equ KNOWN, 14
.equ FROM, 0
.equ BETWEEN, 1
.equ MAXRULE, 4000
.equ SHOVEL, 19 | 8 << 5 | 15 << 10 | 22 << 15 | 5 << 20 | 12 << 25

.bss
rules:  .skip (MAXRULE + 1) * 16

BEGIN
    PARSE_CONSTANTS
    xor r12d, r12d                   # rules hung, * 16
    sub rsp, (MAXNODE + 1) * 4       # stack of newly known nodes
line:                                # ebx = target, r13 = a, r14 = b
    cmp byte ptr [rsi], 'A'
    jb  bad_input                    # ran out of lines
    NAME
    mov ebx, eax
    add rsi, 4                       # " is "
    movzx eax, byte ptr [rsi]
    cmp al, 'a'
    je  at
    cmp al, 'b'
    je  between

    INT r13d                         # "<dx>,<dy> from A"
    inc rsi
    INT r14d
    add rsi, 6
    NAME
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line                         # nothing new to learn
    cmp word ptr [nodes + rax + KNOWN], 0
    je  1f
    add r13d, [nodes + rax + X]
    add r14d, [nodes + rax + Y]
    jmp place
1:  add r12d, 16
    cmp r12d, MAXRULE * 16
    ja  too_big
    mov [rules + r12], bx
    mov word ptr [rules + r12 + 6], FROM
    mov [rules + r12 + 8], r13d
    mov [rules + r12 + 12], r14d
    movzx ecx, word ptr [nodes + rax + WAIT]
    mov [rules + r12 + 4], cx
    mov ecx, r12d
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp line

at: add rsi, 3                       # "at <x>,<y>"
    INT r13d
    inc rsi
    INT r14d
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line
    jmp place

between:
    add rsi, 8                       # "between A and B"
    NAME
    mov r13d, eax
    add rsi, 5
    NAME
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line
    cmp word ptr [nodes + rax + KNOWN], 0
    je  4f                           # wait for eax, then look at r13
    xchg eax, r13d
    cmp word ptr [nodes + rax + KNOWN], 0
    je  4f
    mov ecx, r13d
    mov r13d, [nodes + rax + X]
    mov r14d, [nodes + rax + Y]
    add r13d, [nodes + rcx + X]
    add r14d, [nodes + rcx + Y]
    sar r13d, 1
    sar r14d, 1
    jmp place
4:  add r12d, 16
    cmp r12d, MAXRULE * 16
    ja  too_big
    mov [rules + r12], bx
    mov [rules + r12 + 2], r13w
    mov word ptr [rules + r12 + 6], BETWEEN
    movzx ecx, word ptr [nodes + rax + WAIT]
    mov [rules + r12 + 4], cx
    mov ecx, r12d
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp line

    # ---- node ebx is at (r13d, r14d): record it and everything that follows ----
place:
    xor ebp, ebp                     # stack height
    xor r15d, r15d
set_node:
    mov [nodes + rbx + X], r13d
    mov [nodes + rbx + Y], r14d
    mov word ptr [nodes + rbx + KNOWN], 1
    cmp dword ptr [nodes + rbx + KEY], SHOVEL
    je  found
    cmp word ptr [nodes + rbx + WAIT], 0
    je  5f
    mov [rsp + rbp * 4], ebx
    inc ebp
5:  test r15d, r15d
    jnz waiting                      # in the middle of a list
next_node:
    xor r15d, r15d
    test ebp, ebp
    jz  line
    dec ebp
    mov edi, [rsp + rbp * 4]         # edi = known node
    movzx r15d, word ptr [nodes + rdi + WAIT]
    shl r15d, 4
waiting:                             # r15 = rule
    test r15d, r15d
    jz  next_node
    mov ecx, r15d
    movzx r15d, word ptr [rules + rcx + 4]
    shl r15d, 4
    movzx ebx, word ptr [rules + rcx]
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne waiting
    mov r13d, [nodes + rdi + X]
    mov r14d, [nodes + rdi + Y]
    cmp word ptr [rules + rcx + 6], FROM
    jne 6f
    add r13d, [rules + rcx + 8]
    add r14d, [rules + rcx + 12]
    jmp set_node
6:  movzx eax, word ptr [rules + rcx + 2]
    cmp word ptr [nodes + rax + KNOWN], 0
    je  7f
    add r13d, [nodes + rax + X]
    add r14d, [nodes + rax + Y]
    sar r13d, 1
    sar r14d, 1
    jmp set_node
7:  mov [rules + rcx + 2], di        # now wait for the other one
    movzx edx, word ptr [nodes + rax + WAIT]
    mov [rules + rcx + 4], dx
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp waiting

found:
    movsxd rax, r13d
    movsxd rdx, r14d
    jmp print_xy
