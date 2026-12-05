# Advent of Code 2026 - Day 4, Part 1
# x86-64 Linux, raw syscalls, no libc.
# For each line, find the smallest period p such that every pair of known
# symbols p apart (any multiple) agrees ('?' matches anything). Sum the periods.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20          # max input size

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

    # ---- per line ----
    lea rsi, [rip + buf]             # rsi = cursor
    lea r8,  [rsi + rbp]             # r8  = end of data
    xor r15d, r15d                   # r15 = total
line:
    cmp rsi, r8
    jae done
    mov rbx, rsi                     # rbx = line start
find_eol:
    cmp rsi, r8
    jae have_line
    mov al, [rsi]
    cmp al, 10
    je  have_line
    cmp al, 13
    je  have_line
    inc rsi
    jmp find_eol
have_line:
    mov r12, rsi
    sub r12, rbx                     # r12 = n
    inc rsi                          # skip line terminator
    test r12, r12
    jz  line                         # blank line

    mov r13d, 1                      # r13 = p
try_period:
    cmp r13, r12
    jae found                        # p == n always works
    xor ecx, ecx                     # i
outer:
    cmp rcx, r12
    jae found
    mov al, [rbx + rcx]
    cmp al, '?'
    je  next_i
    lea rdx, [rcx + r13]             # j = i + p
inner:
    cmp rdx, r12
    jae next_i
    mov dil, [rbx + rdx]
    cmp dil, '?'
    je  next_j
    cmp dil, al
    jne bad_period
next_j:
    add rdx, r13
    jmp inner
next_i:
    inc rcx
    jmp outer
bad_period:
    inc r13
    jmp try_period
found:
    add r15, r13
    jmp line

done:
    # ---- print r15 in decimal ----
    mov rax, r15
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
