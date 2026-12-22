# Advent of Code 2026 - Day 5, Part 1: every value reachable in up to 3 presses.
# Values from the first two presses are kept for expansion; values from the third
# only need to be summed the first time they appear.
.include "day05/buttons.inc"

.equ SMALL, 1 << 15                  # values below this use a bitmap

.bss
extra:  .skip 8 << 16                # larger values seen: a plain list

BEGIN
    call parse_buttons
    lea r13, [rip + buf + 1024]      # bitmap, on the page the input is already on
    cmp rbp, 1024 - 64
    ja  too_big
    sub rsp, (1 + MAXBTN + MAXBTN * MAXBTN) * 8
    mov qword ptr [rsp], 0           # values to expand
    or  byte ptr [r13], 1
    mov r14d, 1                      # how many
    xor r15d, r15d                   # sum
    xor ebp, ebp                     # next to expand
    xor ebx, ebx                     # larger values seen
    mov r9d, 1                       # end of this level
    mov r12d, 3                      # levels left
level:
    cmp ebp, r9d
    jae level_end
    lea r10, [rip + buttons]
press:
    mov rax, [rsp + rbp * 8]
    mov ecx, [r10]
    cmp ecx, B_LINEAR
    jne 1f
    imul rax, [r10 + 8]
    add rax, [r10 + 16]
    jmp pressed
1:  cmp ecx, B_DIV
    jne 2f
    xor edx, edx
    div qword ptr [r10 + 8]
    jmp pressed
2:  cmp ecx, B_END
    je  value_done
    call digits
pressed:                             # rax = new value
    cmp rax, SMALL
    jae large
    mov edx, eax
    shr edx, 3
    mov edi, eax
    and edi, 7
    movzx ecx, byte ptr [r13 + rdx]
    bts ecx, edi
    jc  next_button
    mov [r13 + rdx], cl
new_value:
    add r15, rax
    cmp r12d, 1
    je  next_button
    mov [rsp + r14 * 8], rax
    inc r14d
next_button:
    add r10, BTN
    jmp press
value_done:
    inc ebp
    jmp level
level_end:
    mov r9d, r14d
    dec r12d
    jnz level
    mov rax, r15
    jmp print_u64

large:
    lea rdi, [rip + extra]
    xor ecx, ecx
1:  cmp ecx, ebx
    jae 2f
    cmp [rdi + rcx * 8], rax
    je  next_button
    inc ecx
    jmp 1b
2:  mov [rdi + rbx * 8], rax
    inc ebx
    jmp new_value
