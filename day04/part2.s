# Advent of Code 2026 - Day 4, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Join all lines into one string, then find the smallest period p such that
# every residue class mod p holds at most one known symbol ('?' matches anything).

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
.lcomm seen,   BUFSZ          # first known symbol per residue
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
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

    # ---- drop line breaks, compacting buf in place; r12 = length ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    mov rbx, rsi                     # rbx = string start
    mov rdi, rsi                     # write cursor
compact:
    cmp rsi, r8
    jae compact_done
    mov al, [rsi]
    inc rsi
    cmp al, 10
    je  compact
    cmp al, 13
    je  compact
    mov [rdi], al
    inc rdi
    jmp compact
compact_done:
    mov r12, rdi
    sub r12, rbx                     # r12 = n
    lea r14, [rip + seen]

    mov r13d, 1                      # r13 = p
try_period:
    cmp r13, r12
    jae found                        # p >= n always works
    # seen[0..p) = 0
    mov rdi, r14
    mov rcx, r13
    xor eax, eax
    rep stosb
    xor ecx, ecx                     # k
    xor edx, edx                     # r = k mod p
scan:
    cmp rcx, r12
    jae found
    mov al, [rbx + rcx]
    cmp al, '?'
    je  next_k
    mov sil, [r14 + rdx]
    test sil, sil
    jnz have_seen
    mov [r14 + rdx], al
    jmp next_k
have_seen:
    cmp sil, al
    jne bad_period
next_k:
    inc rcx
    inc rdx
    cmp rdx, r13
    jne scan
    xor edx, edx
    jmp scan
bad_period:
    inc r13
    jmp try_period
found:
    test r12, r12
    jnz 1f
    xor r13d, r13d                   # empty input
1:  mov r15, r13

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
