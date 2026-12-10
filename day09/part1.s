# Advent of Code 2026 - Day 9, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Each cell holds a bitmask of possible trace shapes; propagate local
# (arc) consistency over the four sides until nothing changes, then sum
# cost * position factor for every cell whose shape is fully determined.
#
# Shape bits: 0 '|'  1 '-'  2 'F'  3 '7'  4 'L'  5 'J'   (0 = obstruction)

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20
.equ MAXW,  256                      # max padded side length
.equ ALL,   0x3F

.section .bss
.lcomm buf,    BUFSZ
.lcomm grid,   MAXW * MAXW
.lcomm outbuf, 32

.section .data
# tbl+0: masks of shapes connecting Up, Right, Down, Left
# tbl+8: grid offsets for Up, Right, Down, Left (filled at runtime)
tbl:
    .byte 0x31, 0x16, 0x0D, 0x2A, 0, 0, 0, 0
    .quad 0, 1, 0, -1
costs:
    .byte 2, 3, 5, 7, 11, 13

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_size:  .ascii "error: grid too large\n"
.equ msg_size_len, . - msg_size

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

    # ---- dimensions: r12 = W, r13 = H, r14 = padded stride ----
    lea rsi, [rip + buf]
    xor ecx, ecx
find_w:
    cmp rcx, rbp
    jae got_w
    cmp byte ptr [rsi + rcx], 10
    je  got_w
    inc rcx
    jmp find_w
got_w:
    mov r12, rcx
    lea rax, [rbp + 1]
    lea rcx, [r12 + 1]
    xor edx, edx
    div rcx
    mov r13, rax
    lea r14, [r12 + 2]
    cmp r14, MAXW
    ja  too_big
    lea rax, [r13 + 2]
    cmp rax, MAXW
    ja  too_big

    lea rbp, [rip + tbl]
    mov rax, r14
    neg rax
    mov [rbp + 8], rax               # Up
    mov [rbp + 24], r14              # Down
    lea r15, [rip + grid]

    # ---- fill grid (border stays 0 = obstruction) ----
    xor r8d, r8d                     # row
fill_r:
    cmp r8, r13
    jae fill_done
    xor r9d, r9d                     # col
fill_c:
    cmp r9, r12
    jae fill_next_r
    lea rax, [r12 + 1]
    imul rax, r8
    add rax, r9
    movzx eax, byte ptr [rsi + rax]
    xor edx, edx
    cmp al, '#'
    je  1f
    mov edx, ALL
    cmp al, '.'
    je  1f
    mov edx, 0x01
    cmp al, '|'
    je  1f
    mov edx, 0x02
    cmp al, '-'
    je  1f
    mov edx, 0x04
    cmp al, 'F'
    je  1f
    mov edx, 0x08
    cmp al, '7'
    je  1f
    mov edx, 0x10
    cmp al, 'L'
    je  1f
    mov edx, 0x20
    cmp al, 'J'
    je  1f
    xor edx, edx
1:  lea rax, [r8 + 1]
    imul rax, r14
    add rax, r9
    mov byte ptr [r15 + rax + 1], dl
    inc r9
    jmp fill_c
fill_next_r:
    inc r8
    jmp fill_r
fill_done:

    # ---- propagate until fixpoint ----
prop:
    xor r10d, r10d                   # changed flag
    mov r8d, 1
prop_r:
    cmp r8, r13
    ja  prop_end
    mov r9d, 1
prop_c:
    cmp r9, r12
    ja  prop_next_r
    mov rax, r8
    imul rax, r14
    add rax, r9                      # idx
    movzx ebx, byte ptr [r15 + rax]  # s
    test ebx, ebx
    jz  prop_skip
    mov edi, ebx                     # keep
    xor ecx, ecx                     # direction d
prop_d:
    mov rdx, [rbp + 8 + rcx * 8]
    add rdx, rax
    movzx edx, byte ptr [r15 + rdx]  # neighbour domain
    mov esi, ecx
    xor esi, 2
    movzx esi, byte ptr [rbp + rsi]  # neighbour's mask toward us
    movzx r11d, byte ptr [rbp + rcx] # our mask toward it
    test edx, esi
    jnz 2f
    not r11d                         # neighbour can't connect: drop d
    and edi, r11d
    jmp 3f
2:  test edx, edx
    jz  3f
    not esi
    and esi, edx
    and esi, ALL
    jnz 3f
    and edi, r11d                    # neighbour must connect: keep d
3:  inc ecx
    cmp ecx, 4
    jb  prop_d
    cmp edi, ebx
    je  prop_skip
    mov byte ptr [r15 + rax], dil
    mov r10d, 1
prop_skip:
    inc r9
    jmp prop_c
prop_next_r:
    inc r8
    jmp prop_r
prop_end:
    test r10d, r10d
    jnz prop

    # ---- sum determined cells ----
    xor r10d, r10d                   # total
    lea rsi, [rip + costs]
    mov r8d, 1
sum_r:
    cmp r8, r13
    ja  sum_done
    mov r9d, 1
sum_c:
    cmp r9, r12
    ja  sum_next_r
    mov rax, r8
    imul rax, r14
    add rax, r9
    movzx ebx, byte ptr [r15 + rax]
    test ebx, ebx
    jz  4f
    lea eax, [rbx - 1]
    test eax, ebx
    jnz 4f                           # more than one shape possible
    bsf ecx, ebx
    movzx ecx, byte ptr [rsi + rcx]
    lea rax, [r9 - 1]
    imul rax, rax, 1000
    add rax, r8                      # 1 + (r-1) + 1000*(c-1)
    imul rax, rcx
    add r10, rax
4:  inc r9
    jmp sum_c
sum_next_r:
    inc r8
    jmp sum_r
sum_done:
    mov rax, r10

    # ---- print rax in decimal ----
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
5:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 5b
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
    lea rsi, [rip + msg_size]
    mov edx, msg_size_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
