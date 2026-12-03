# Advent of Code 2026 - Day 3, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Count axis-aligned squares whose four corners are all '#'.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 22          # max input size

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

    # fd = open(path, O_RDONLY)
    mov eax, SYS_OPEN
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js  open_failed
    mov rbx, rax                     # rbx = fd

    # read whole file into buf; rbp = bytes read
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

    # ---- grid shape ----
    # r8 = buf, r10 = width W, r9 = stride S = W + 1, r11 = rows R
    lea r8, [rip + buf]
    xor r10d, r10d
1:  cmp r10, rbp
    jae 2f
    cmp byte ptr [r8 + r10], 10
    je  2f
    inc r10
    jmp 1b
2:  lea r9, [r10 + 1]
    lea rax, [rbp + 1]               # +1 covers a missing final newline
    xor edx, edx
    div r9
    mov r11, rax

    # ---- count squares ----
    xor r15d, r15d                   # count
    xor r12d, r12d                   # r
row:
    cmp r12, r11
    jae done
    xor r13d, r13d                   # c
col:
    cmp r13, r10
    jae next_row
    mov rsi, r12
    imul rsi, r9
    add rsi, r13
    add rsi, r8                      # rsi = &grid[r][c]
    cmp byte ptr [rsi], '#'
    jne next_col
    # kmax = min(R - r, W - c) - 1
    mov rcx, r11
    sub rcx, r12
    mov rax, r10
    sub rax, r13
    cmp rax, rcx
    cmovb rcx, rax
    dec rcx
    mov r14d, 1                      # k
    mov rdx, r9                      # k * S
size:
    cmp r14, rcx
    ja  next_col
    cmp byte ptr [rsi + r14], '#'          # top-right
    jne next_size
    cmp byte ptr [rsi + rdx], '#'          # bottom-left
    jne next_size
    lea rdi, [rsi + rdx]
    cmp byte ptr [rdi + r14], '#'          # bottom-right
    jne next_size
    inc r15
next_size:
    inc r14
    add rdx, r9
    jmp size
next_col:
    inc r13
    jmp col
next_row:
    inc r12
    jmp row
done:
    mov rax, r15

    # ---- print rax in decimal ----
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10           # '\n'
    mov ecx, 10
3:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 3b
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi                     # length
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
