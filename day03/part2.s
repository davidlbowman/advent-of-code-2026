# Advent of Code 2026 - Day 3, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Count squares at any rotation whose four corners are all '#'.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 22          # max input size
.equ MAXTREES, 1 << 20       # trees beyond this are ignored

.section .bss
.lcomm buf,    BUFSZ
.lcomm trees,  MAXTREES * 8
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

    # ---- list trees as (row, col) dword pairs; rbx = list, r12 = count ----
    lea rbx, [rip + trees]
    xor r12d, r12d
    xor ecx, ecx                     # r
    xor edx, edx                     # c
    xor esi, esi                     # offset
scan:
    cmp rsi, rbp
    jae scan_done
    mov al, byte ptr [r8 + rsi]
    inc rsi
    cmp al, 10
    jne 4f
    inc rcx
    xor edx, edx
    jmp scan
4:  cmp al, '#'
    jne 5f
    cmp r12, MAXTREES
    jae 5f
    mov dword ptr [rbx + r12 * 8], ecx
    mov dword ptr [rbx + r12 * 8 + 4], edx
    inc r12
5:  inc rdx
    jmp scan
scan_done:

    # ---- for each ordered pair p -> q, the edge rotated 90 degrees gives
    #      the other two corners p + w, q + w. Each square is seen 4 times. ----
    xor r15d, r15d                   # count
    xor r13d, r13d                   # i
outer:
    cmp r13, r12
    jae counted
    movsxd rax, dword ptr [rbx + r13 * 8]       # pr
    movsxd rcx, dword ptr [rbx + r13 * 8 + 4]   # pc
    xor r14d, r14d                   # j
inner:
    cmp r14, r12
    jae next_i
    cmp r14, r13
    je  next_j
    movsxd rdi, dword ptr [rbx + r14 * 8]       # qr
    movsxd rsi, dword ptr [rbx + r14 * 8 + 4]   # qc
    # w = (dc, -dr) where dr = qr - pr, dc = qc - pc
    # corner a = (pr + dc, pc - dr), corner b = (qr + dc, qc - dr)
    mov rdx, rsi
    sub rdx, rcx                     # dc
    mov rbp, rdi
    sub rbp, rax                     # dr (rbp: input length no longer needed)
    # corner a
    push rdi
    push rsi
    lea rdi, [rax + rdx]             # row
    mov rsi, rcx
    sub rsi, rbp                     # col
    call is_tree
    pop rsi
    pop rdi
    jz  next_j
    add rdi, rdx                     # qr + dc
    sub rsi, rbp                     # qc - dr
    call is_tree
    jz  next_j
    inc r15
next_j:
    inc r14
    jmp inner
next_i:
    inc r13
    jmp outer
counted:
    mov rax, r15
    shr rax, 2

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

# is_tree: ZF clear if (rdi = row, rsi = col) is inside the grid and holds '#'.
# Uses r8 = grid, r9 = stride, r10 = width, r11 = rows. Clobbers rdi.
is_tree:
    cmp rdi, r11
    jae 6f                           # unsigned: negative rows too
    cmp rsi, r10
    jae 6f
    imul rdi, r9
    add rdi, rsi
    cmp byte ptr [r8 + rdi], '#'
    jne 6f
    or  edi, 1                       # any nonzero result: ZF = 0
    test rdi, rdi
    ret
6:  xor edi, edi                     # ZF = 1
    ret
