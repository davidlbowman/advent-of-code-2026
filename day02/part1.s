# Advent of Code 2026 - Day 2, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Waypoints repeat r o y g b v. For each instruction, move forward to the next
# waypoint of that color (distance 1..6) and sum the distances.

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
msg_usage: .ascii "usage: part1 <input-file>\n"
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

    # ---- walk the program ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]
    lea r9,  [rip + color_of]
    xor ecx, ecx                     # current color index (start at red)
    xor r10d, r10d                   # total distance
walk:
    cmp rsi, r8
    jae walk_done
    movzx eax, byte ptr [rsi]
    inc rsi
    movzx eax, byte ptr [r9 + rax]
    cmp eax, 0xFF
    je  walk                         # skip newlines and other bytes
    mov edx, eax
    sub edx, ecx                     # target - current
    jg  1f
    add edx, 6                       # wrap: 0 means a full lap of 6
1:  add r10, rdx
    mov ecx, eax
    jmp walk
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
