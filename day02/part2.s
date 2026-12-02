# Advent of Code 2026 - Day 2, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Waypoints repeat r o y g b v. Rearrange the program greedily: at each step
# use the remaining color that moves the robot furthest. Sum the distances.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 24

.section .bss
.lcomm buf,    BUFSZ
.lcomm outbuf, 32
.lcomm counts, 6 * 8

.section .data
# color letter -> position in the cycle (0..5); 0xFF = not a color
color_of:
.org color_of + 'b', 0xFF
    .byte 4
.org color_of + 'g', 0xFF
    .byte 3
.org color_of + 'o', 0xFF
    .byte 1
.org color_of + 'r', 0xFF
    .byte 0
.org color_of + 'v', 0xFF
    .byte 5
.org color_of + 'y', 0xFF
    .byte 2
.org color_of + 256, 0xFF

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open

.section .text
_start:
    cmp qword ptr [rsp], 2
    jb  usage
    mov rdi, [rsp + 16]

    mov eax, SYS_OPEN
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js  open_failed
    mov rbx, rax

    xor ebp, ebp
read_loop:
    mov rdx, BUFSZ
    sub rdx, rbp
    jz  read_done
    mov eax, SYS_READ
    mov rdi, rbx
    lea rsi, [rip + buf]
    add rsi, rbp
    syscall
    test rax, rax
    jle read_done
    add rbp, rax
    jmp read_loop
read_done:
    mov eax, SYS_CLOSE
    mov rdi, rbx
    syscall

    # ---- count each color in the program ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]
    lea r9,  [rip + color_of]
    lea r11, [rip + counts]
    xor r12d, r12d                   # number of instructions
count:
    cmp rsi, r8
    jae count_done
    movzx eax, byte ptr [rsi]
    inc rsi
    movzx eax, byte ptr [r9 + rax]
    cmp eax, 0xFF
    je  count
    inc qword ptr [r11 + rax * 8]
    inc r12
    jmp count
count_done:

    # ---- greedy: always take the color that moves furthest ----
    # From color p, color p is 6 away, p-1 is 5 away, ..., p+1 is 1 away.
    xor ecx, ecx                     # current color (start at red)
    xor r10d, r10d                   # total distance
step:
    test r12, r12
    jz  walk_done
    mov edx, 6                       # candidate distance, 6 down to 1
    mov eax, ecx                     # candidate color
try:
    cmp qword ptr [r11 + rax * 8], 0
    jne take
    dec eax                          # next candidate: one color back
    jns 3f
    mov eax, 5
3:  dec edx
    jmp try                          # some color always remains
take:
    dec qword ptr [r11 + rax * 8]
    add r10, rdx
    mov ecx, eax
    dec r12
    jmp step
walk_done:

    # ---- print r10 in decimal ----
    mov rax, r10
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
2:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 2b
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

usage:
    lea rsi, [rip + msg_usage]
    mov edx, msg_usage_len
    jmp die
open_failed:
    lea rsi, [rip + msg_open]
    mov edx, msg_open_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
