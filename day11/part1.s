# Advent of Code 2026 - Day 11, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Run the accumulator program once, starting from acc = 2026.
#   "acc = acc + X [if acc </> Y]"   or   "acc = X - acc [if acc </> Y]"

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20
.equ START, 2026

.section .bss
.lcomm buf,    BUFSZ
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open

.section .text
_start:
    cmp qword ptr [rsp], 2           # argc
    jb  usage
    mov rdi, [rsp + 16]              # argv[1]

    mov eax, SYS_OPEN
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js  open_failed
    mov rbx, rax                     # rbx = fd

    xor ebp, ebp                     # rbp = bytes read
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

    lea rsi, [rip + buf]             # rsi = cursor
    lea r15, [rsi + rbp]             # r15 = end
    mov r14, START                   # r14 = acc

line:
    cmp rsi, r15
    jae print
    cmp byte ptr [rsi], 10
    jne 1f
    inc rsi
    jmp line
1:  mov rdi, rsi                     # rdi = end of line
2:  cmp rdi, r15
    jae 3f
    cmp byte ptr [rdi], 10
    je  3f
    inc rdi
    jmp 2b
3:  movzx r13d, byte ptr [rsi + 6]   # 'a' = add form, else X - acc
    add rsi, 6
    call parse_num
    mov r12, rax                     # r12 = X
    # condition: look for '<' or '>' before end of line
    xor r11d, r11d                   # 0 = unconditional
4:  cmp rsi, rdi
    jae 5f
    movzx eax, byte ptr [rsi]
    inc rsi
    cmp al, '<'
    je  6f
    cmp al, '>'
    jne 4b
6:  mov r11d, eax
    call parse_num                   # rax = Y
    cmp r11b, '<'
    jne 7f
    cmp r14, rax
    jge done_line
    jmp 5f
7:  cmp r14, rax
    jle done_line
5:  cmp r13b, 'a'
    jne 8f
    add r14, r12
    jmp done_line
8:  mov rax, r12
    sub rax, r14
    mov r14, rax
done_line:
    mov rsi, rdi
    jmp line

# parse a signed integer at or after rsi (skips non-number text) -> rax
parse_num:
    xor ecx, ecx                     # sign flag
9:  movzx eax, byte ptr [rsi]
    cmp al, '-'
    jne 10f
    movzx edx, byte ptr [rsi + 1]
    sub edx, '0'
    cmp edx, 9
    ja  11f
    mov ecx, 1
    inc rsi
    jmp 12f
10: sub eax, '0'
    cmp eax, 9
    jbe 12f
11: inc rsi
    jmp 9b
12: xor eax, eax
13: movzx edx, byte ptr [rsi]
    sub edx, '0'
    cmp edx, 9
    ja  14f
    imul rax, rax, 10
    add rax, rdx
    inc rsi
    jmp 13b
14: test ecx, ecx
    jz  15f
    neg rax
15: ret

print:
    mov rax, r14
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov rbx, rax                     # remember sign
    test rax, rax
    jns 16f
    neg rax
16: mov ecx, 10
17: xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 17b
    test rbx, rbx
    jns 18f
    dec rsi
    mov byte ptr [rsi], '-'
18: lea rdx, [rip + outbuf + 32]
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
