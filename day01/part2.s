# Advent of Code 2026 - Day 1, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Count occurrences of each ID, take the three least frequent, print their product.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20          # max input size
.equ MAXID, 1 << 20          # IDs >= this are clamped (ignored)

.section .bss
.lcomm buf,    BUFSZ
.lcomm counts, MAXID * 4
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_few:   .ascii "error: fewer than three distinct IDs\n"
.equ msg_few_len, . - msg_few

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

    # ---- parse numbers, bump counts[id] ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea r9,  [rip + counts]
    xor ecx, ecx                     # current number
    xor edx, edx                     # 1 if inside a number
parse:
    cmp rsi, r8
    jae parse_end
    movzx eax, byte ptr [rsi]
    inc rsi
    sub eax, '0'
    cmp eax, 9
    ja  not_digit                    # unsigned: catches < '0' too
    imul rcx, rcx, 10
    add rcx, rax
    cmp rcx, MAXID
    jb  1f
    mov ecx, MAXID                   # saturate, avoid overflow
1:  mov edx, 1
    jmp parse
not_digit:
    test edx, edx
    jz  parse
    cmp rcx, MAXID
    jae 2f
    inc dword ptr [r9 + rcx * 4]
2:  xor ecx, ecx
    xor edx, edx
    jmp parse
parse_end:
    test edx, edx                    # number with no trailing newline
    jz  find_top
    cmp rcx, MAXID
    jae find_top
    inc dword ptr [r9 + rcx * 4]

    # ---- find bottom three (count, id), ignoring IDs that never appear ----
    # r10/r11 = 1st, r12/r13 = 2nd, r14/r15 = 3rd (smallest first)
find_top:
    mov r10d, 0xFFFFFFFF             # "infinity" counts
    mov r12d, 0xFFFFFFFF
    mov r14d, 0xFFFFFFFF
    xor r11d, r11d
    xor r13d, r13d
    xor r15d, r15d
    xor edi, edi                     # id
scan:
    cmp rdi, MAXID
    jae scan_done
    mov eax, dword ptr [r9 + rdi * 4]
    test eax, eax
    jz  next
    cmp rax, r10
    jb  new_first
    cmp rax, r12
    jb  new_second
    cmp rax, r14
    jb  new_third
    jmp next
new_first:
    mov r14, r12
    mov r15, r13
    mov r12, r10
    mov r13, r11
    mov r10, rax
    mov r11, rdi
    jmp next
new_second:
    mov r14, r12
    mov r15, r13
    mov r12, rax
    mov r13, rdi
    jmp next
new_third:
    mov r14, rax
    mov r15, rdi
next:
    inc rdi
    jmp scan
scan_done:
    cmp r14d, 0xFFFFFFFF
    je  too_few

    # product = id1 * id2 * id3
    mov rax, r11
    imul rax, r13
    imul rax, r15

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
    jmp die
too_few:
    lea rsi, [rip + msg_few]
    mov edx, msg_few_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
