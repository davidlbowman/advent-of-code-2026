# Advent of Code 2026 - Day 11, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Count the inputs that the accumulator program maps to 2026. Walk the
# program backwards, carrying the set of accumulator values that still
# reach 2026 as a sorted list of disjoint intervals. For each instruction
# the new set is (preimage of the set, restricted to where the condition
# holds) united with (the set, restricted to where it fails). Both halves
# come out sorted, so a merge with coalescing keeps the list canonical.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20
.equ TARGET, 2026
.equ MAXI,   1 << 21                # intervals per buffer
.equ MAXP,   1 << 16                # instructions

.section .bss
.lcomm buf,    BUFSZ
.lcomm outbuf, 32
.lcomm prog,   MAXP * 32             # type (0 add, 1 sub), X, cond (0, '<', '>'), Y
.lcomm tbuf0,  MAXI * 16
.lcomm tbuf1,  MAXI * 16
.lcomm rbuf,   MAXI * 16
.lcomm nbuf,   MAXI * 16
.lcomm rcnt,   8
.lcomm ncnt,   8

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: too many intervals\n"
.equ msg_big_len, . - msg_big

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
    lea rbx, [rip + prog]            # rbx = next instruction slot
    xor r13d, r13d                   # r13 = instruction count

line:
    cmp rsi, r15
    jae parsed
    cmp byte ptr [rsi], 10
    jne 1f
    inc rsi
    jmp line
1:  cmp r13, MAXP
    jae too_big
    mov rdi, rsi                     # rdi = end of line
2:  cmp rdi, r15
    jae 3f
    cmp byte ptr [rdi], 10
    je  3f
    inc rdi
    jmp 2b
3:  xor eax, eax
    cmp byte ptr [rsi + 6], 'a'
    setne al
    mov [rbx], rax                   # type
    add rsi, 6
    call parse_num
    mov [rbx + 8], rax               # X
    mov qword ptr [rbx + 16], 0
4:  cmp rsi, rdi
    jae 5f
    movzx eax, byte ptr [rsi]
    inc rsi
    cmp al, '<'
    je  6f
    cmp al, '>'
    jne 4b
6:  mov [rbx + 16], rax              # cond
    call parse_num
    mov [rbx + 24], rax              # Y
5:  add rbx, 32
    inc r13
    mov rsi, rdi
    jmp line

parsed:
    lea r15, [rip + prog]
    lea r8, [rip + tbuf0]            # r8 = current set, rbx = its size
    lea r9, [rip + tbuf1]            # r9 = spare buffer
    mov qword ptr [r8], TARGET
    mov qword ptr [r8 + 8], TARGET
    mov ebx, 1

step:
    dec r13
    js  count
    mov rax, r13
    shl rax, 5
    add rax, r15
    mov rbp, [rax]                   # type
    mov r10, [rax + 8]               # X
    mov r11, [rax + 16]              # cond
    mov r14, [rax + 24]              # Y

    # ---- R: preimages where the condition holds, ascending ----
    lea rdi, [rip + rbuf]
    xor ecx, ecx                     # rcx = R count
    xor esi, esi                     # rsi = k
r_loop:
    cmp rsi, rbx
    jae r_done
    test rbp, rbp
    jnz 7f
    mov rax, rsi                     # add: [a - X, b - X], same order
    shl rax, 4
    mov rdx, [r8 + rax + 8]
    mov rax, [r8 + rax]
    sub rax, r10
    sub rdx, r10
    jmp 8f
7:  mov rax, rbx                     # sub: [X - b, X - a], reversed order
    sub rax, rsi
    dec rax
    shl rax, 4
    mov rdx, r10
    sub rdx, [r8 + rax]              # hi = X - a
    mov r12, r10
    sub r12, [r8 + rax + 8]          # lo = X - b
    mov rax, r12
8:  cmp r11, '<'
    jne 9f
    lea r12, [r14 - 1]
    cmp rdx, r12
    cmovg rdx, r12
    jmp 10f
9:  cmp r11, '>'
    jne 10f
    lea r12, [r14 + 1]
    cmp rax, r12
    cmovl rax, r12
10: cmp rax, rdx
    jg  11f
    cmp rcx, MAXI
    jae too_big
    mov r12, rcx
    shl r12, 4
    mov [rdi + r12], rax
    mov [rdi + r12 + 8], rdx
    inc rcx
11: inc rsi
    jmp r_loop
r_done:
    mov [rip + rcnt], rcx

    # ---- N: the set where the condition fails ----
    lea rdi, [rip + nbuf]
    xor ecx, ecx
    test r11, r11
    jz  n_done
    xor esi, esi
n_loop:
    cmp rsi, rbx
    jae n_done
    mov rax, rsi
    shl rax, 4
    mov rdx, [r8 + rax + 8]
    mov rax, [r8 + rax]
    cmp r11, '<'
    jne 12f
    cmp rax, r14                     # fails '<': acc >= Y
    cmovl rax, r14
    jmp 13f
12: cmp rdx, r14                     # fails '>': acc <= Y
    cmovg rdx, r14
13: cmp rax, rdx
    jg  14f
    mov r12, rcx
    shl r12, 4
    mov [rdi + r12], rax
    mov [rdi + r12 + 8], rdx
    inc rcx
14: inc rsi
    jmp n_loop
n_done:
    mov [rip + ncnt], rcx

    # ---- merge R and N into r9, coalescing ----
    lea rsi, [rip + rbuf]
    lea rdi, [rip + nbuf]
    mov r10, [rip + rcnt]
    shl r10, 4
    add r10, rsi                     # R end
    shl rcx, 4
    add rcx, rdi                     # N end
    xor ebx, ebx                     # output count
m_loop:
    cmp rsi, r10
    jae 15f
    cmp rdi, rcx
    jae 16f
    mov rax, [rsi]
    cmp rax, [rdi]
    jg  17f
16: mov rax, [rsi]                   # take from R
    mov rdx, [rsi + 8]
    add rsi, 16
    jmp 18f
15: cmp rdi, rcx
    jae m_done
17: mov rax, [rdi]                   # take from N
    mov rdx, [rdi + 8]
    add rdi, 16
18: test rbx, rbx
    jz  19f
    mov r12, rbx
    shl r12, 4
    mov r11, [r9 + r12 - 8]          # last hi
    inc r11
    cmp rax, r11
    jg  19f
    cmp rdx, [r9 + r12 - 8]
    jle m_loop
    mov [r9 + r12 - 8], rdx
    jmp m_loop
19: cmp rbx, MAXI
    jae too_big
    mov r12, rbx
    shl r12, 4
    mov [r9 + r12], rax
    mov [r9 + r12 + 8], rdx
    inc rbx
    jmp m_loop
m_done:
    xchg r8, r9
    jmp step

count:
    xor eax, eax                     # sum of interval lengths
    xor ecx, ecx
20: cmp rcx, rbx
    jae print
    mov rdx, rcx
    shl rdx, 4
    add rax, [r8 + rdx + 8]
    sub rax, [r8 + rdx]
    inc rax
    inc rcx
    jmp 20b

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
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
21: xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 21b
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
    jmp die
too_big:
    lea rsi, [rip + msg_big]
    mov edx, msg_big_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
