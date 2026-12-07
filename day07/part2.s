# Advent of Code 2026 - Day 7, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Location X is never defined directly: it only follows from equating several
# definitions of other locations. Treat every instruction as a linear equation,
# solve with Gauss-Jordan elimination (doubles), and print X as "x,y".

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20          # max input size
.equ MAXN,  2046             # max distinct names (matrix width MAXN + 2)
.equ MAXR,  2048             # max rules (lines) = matrix rows
.equ RSZ,   48               # rule record size

# rule record: +0 type (0 at, 1 from, 2 between), +8 target, +16 a, +24 b,
#              +32 x / dx, +40 y / dy
.equ T_AT,   0
.equ T_FROM, 1
.equ T_BTW,  2

.equ TARGET, 0x58            # "X" packed one byte per letter

.section .bss
.lcomm buf,    BUFSZ
.lcomm names,  MAXN * 8      # packed names, index = location id
.lcomm rules,  MAXR * RSZ
.lcomm matrix, MAXR * (MAXN + 2) * 8
.lcomm pivrow, MAXN * 8      # per column: pivot row + 1, or 0
.lcomm target_id, 8
.lcomm outbuf, 64

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: too many names or rules\n"
.equ msg_big_len, . - msg_big
msg_none:  .ascii "error: X cannot be located\n"
.equ msg_none_len, . - msg_none

.balign 16
absmask:  .quad 0x7fffffffffffffff, 0
one:      .double 1.0
two:      .double 2.0
eps_piv:  .double 1e-9
eps_free: .double 1e-6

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
    mov rdx, BUFSZ - 1               # keep a zero byte after the data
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

    # ---- parse lines into rule records ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea r12, [rip + rules]
    xor r13d, r13d                   # rule count
    lea r14, [rip + names]
    xor r15d, r15d                   # name count
    mov rbx, r12                     # current rule
line_loop:
    cmp rsi, r8
    jae build
    movzx eax, byte ptr [rsi]
    sub eax, 'A'
    cmp eax, 25
    jbe line_start
    inc rsi                          # newline or stray byte
    jmp line_loop
line_start:
    cmp r13, MAXR
    jae too_big
    call read_name
    call intern
    mov [rbx + 8], rax               # target
    add rsi, 4                       # " is "
    movzx eax, byte ptr [rsi]
    cmp al, 'a'
    je  rule_at
    cmp al, 'b'
    je  rule_btw
    # "<dx>,<dy> from NAME"
    call parse_int
    mov [rbx + 32], rax
    inc rsi                          # ','
    call parse_int
    mov [rbx + 40], rax
    add rsi, 6                       # " from "
    call read_name
    call intern
    mov [rbx + 16], rax
    mov qword ptr [rbx], T_FROM
    jmp rule_done
rule_at:
    add rsi, 3                       # "at "
    call parse_int
    mov [rbx + 32], rax
    inc rsi                          # ','
    call parse_int
    mov [rbx + 40], rax
    mov qword ptr [rbx], T_AT
    jmp rule_done
rule_btw:
    add rsi, 8                       # "between "
    call read_name
    call intern
    mov [rbx + 16], rax
    add rsi, 5                       # " and "
    call read_name
    call intern
    mov [rbx + 24], rax
    mov qword ptr [rbx], T_BTW
rule_done:
    add rbx, RSZ
    inc r13
    jmp line_loop

build:
    # ---- build the linear system: one row per rule, a column per name ----
    # columns 0..N-1 are locations, N and N+1 are the x and y right-hand sides
    mov rax, TARGET
    call intern
    mov [rip + target_id], rax
    lea r9,  [rip + matrix]
    lea r11, [r15 + 2]               # W = columns
    lea r10, [r11 * 8]               # row stride in bytes
    movsd xmm6, [rip + one]
    movsd xmm7, [rip + two]
    mov rbx, r12
    xor ecx, ecx
build_loop:
    cmp rcx, r13
    jae elim
    mov rdi, rcx
    imul rdi, r10
    add rdi, r9                      # row pointer
    mov rax, [rbx]
    mov rdx, [rbx + 8]               # target
    cmp rax, T_FROM
    je  b_from
    ja  b_btw
    # target = (x, y)
    movsd xmm0, [rdi + rdx * 8]
    addsd xmm0, xmm6
    movsd [rdi + rdx * 8], xmm0
    jmp b_rhs
b_from:
    # target - other = (dx, dy)
    movsd xmm0, [rdi + rdx * 8]
    addsd xmm0, xmm6
    movsd [rdi + rdx * 8], xmm0
    mov rdx, [rbx + 16]
    movsd xmm0, [rdi + rdx * 8]
    subsd xmm0, xmm6
    movsd [rdi + rdx * 8], xmm0
b_rhs:
    cvtsi2sd xmm0, qword ptr [rbx + 32]
    movsd [rdi + r15 * 8], xmm0
    cvtsi2sd xmm0, qword ptr [rbx + 40]
    movsd [rdi + r15 * 8 + 8], xmm0
    jmp b_next
b_btw:
    # 2 target - a - b = 0
    movsd xmm0, [rdi + rdx * 8]
    addsd xmm0, xmm7
    movsd [rdi + rdx * 8], xmm0
    mov rdx, [rbx + 16]
    movsd xmm0, [rdi + rdx * 8]
    subsd xmm0, xmm6
    movsd [rdi + rdx * 8], xmm0
    mov rdx, [rbx + 24]
    movsd xmm0, [rdi + rdx * 8]
    subsd xmm0, xmm6
    movsd [rdi + rdx * 8], xmm0
b_next:
    add rbx, RSZ
    inc rcx
    jmp build_loop

    # ---- Gauss-Jordan elimination with partial pivoting ----
    # rcx = column, rbp = next pivot row, r8 = pivot row pointer
elim:
    movsd xmm5, [rip + absmask]
    xor ebp, ebp
    xor ecx, ecx
col_loop:
    cmp rcx, r15
    jae elim_done
    cmp rbp, r13
    jae elim_done
    # find the row >= rbp with the largest |m[row][c]|
    mov rsi, rbp
    xorpd xmm1, xmm1
    mov rdx, rbp
find_loop:
    cmp rdx, r13
    jae find_done
    mov rdi, rdx
    imul rdi, r10
    add rdi, r9
    movsd xmm0, [rdi + rcx * 8]
    andpd xmm0, xmm5
    comisd xmm0, xmm1
    jbe 1f
    movapd xmm1, xmm0
    mov rsi, rdx
1:  inc rdx
    jmp find_loop
find_done:
    comisd xmm1, [rip + eps_piv]
    jbe col_next                     # no pivot in this column
    # swap rows rsi and rbp (columns c..W-1; earlier ones are zero)
    mov r8, rbp
    imul r8, r10
    add r8, r9
    imul rsi, r10
    add rsi, r9
    mov rax, rcx
2:  cmp rax, r11
    jae 3f
    movsd xmm0, [r8 + rax * 8]
    movsd xmm1, [rsi + rax * 8]
    movsd [r8 + rax * 8], xmm1
    movsd [rsi + rax * 8], xmm0
    inc rax
    jmp 2b
3:  # scale the pivot row so m[p][c] = 1
    movsd xmm2, xmm6
    divsd xmm2, [r8 + rcx * 8]
    mov rax, rcx
4:  cmp rax, r11
    jae 5f
    movsd xmm0, [r8 + rax * 8]
    mulsd xmm0, xmm2
    movsd [r8 + rax * 8], xmm0
    inc rax
    jmp 4b
5:  movsd [r8 + rcx * 8], xmm6
    lea rax, [rbp + 1]
    lea rdx, [rip + pivrow]
    mov [rdx + rcx * 8], rax         # pivot row + 1 for this column
    # clear column c from every other row
    xor edx, edx
row_loop:
    cmp rdx, r13
    jae row_done
    cmp rdx, rbp
    je  row_next
    mov rdi, rdx
    imul rdi, r10
    add rdi, r9
    movsd xmm3, [rdi + rcx * 8]      # factor
    xorpd xmm0, xmm0
    ucomisd xmm3, xmm0
    je  row_next
    lea rax, [rcx + 1]
6:  cmp rax, r11
    jae 7f
    movsd xmm0, [r8 + rax * 8]
    mulsd xmm0, xmm3
    movsd xmm1, [rdi + rax * 8]
    subsd xmm1, xmm0
    movsd [rdi + rax * 8], xmm1
    inc rax
    jmp 6b
7:  xorpd xmm0, xmm0
    movsd [rdi + rcx * 8], xmm0
row_next:
    inc rdx
    jmp row_loop
row_done:
    inc rbp
col_next:
    inc rcx
    jmp col_loop
elim_done:

    # ---- the target is fixed if its pivot row has no free columns ----
    mov rbx, [rip + target_id]
    lea rdx, [rip + pivrow]
    mov rax, [rdx + rbx * 8]
    test rax, rax
    jz  not_fixed
    dec rax
    imul rax, r10
    lea r8, [r9 + rax]               # target's row
    movsd xmm2, [rip + eps_free]
    xor ecx, ecx
8:  cmp rcx, r15
    jae 9f
    cmp rcx, rbx
    je  10f
    movsd xmm0, [r8 + rcx * 8]
    andpd xmm0, xmm5
    comisd xmm0, xmm2
    ja  not_fixed
10: inc rcx
    jmp 8b
9:  mov rbx, r8                      # put_signed clobbers r8
    # ---- print "x,y\n" (rounded to the nearest integer) ----
    lea rdi, [rip + outbuf + 64]
    dec rdi
    mov byte ptr [rdi], 10
    cvtsd2si rax, qword ptr [rbx + r15 * 8 + 8]
    call put_signed
    dec rdi
    mov byte ptr [rdi], ','
    cvtsd2si rax, qword ptr [rbx + r15 * 8]
    call put_signed
    mov rsi, rdi
    lea rdx, [rip + outbuf + 64]
    sub rdx, rsi                     # length
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# read_name: rsi -> capital letters packed into rax (one byte each); advances rsi
read_name:
    xor eax, eax
1:  movzx edx, byte ptr [rsi]
    lea ecx, [rdx - 'A']
    cmp ecx, 25
    ja  2f
    shl rax, 8
    or  rax, rdx
    inc rsi
    jmp 1b
2:  ret

# intern: packed name in rax -> location id in rax (adds it if new)
intern:
    xor ecx, ecx
1:  cmp rcx, r15
    jae 2f
    cmp [r14 + rcx * 8], rax
    je  3f
    inc rcx
    jmp 1b
2:  cmp r15, MAXN
    jae too_big
    mov [r14 + r15 * 8], rax
    inc r15
3:  mov rax, rcx
    ret

# parse_int: optional sign then digits at rsi -> rax; advances rsi
parse_int:
    xor eax, eax
    xor ecx, ecx                     # 1 if negative
    movzx edx, byte ptr [rsi]
    cmp dl, '-'
    jne 1f
    mov ecx, 1
    inc rsi
    jmp 2f
1:  cmp dl, '+'
    jne 2f
    inc rsi
2:  movzx edx, byte ptr [rsi]
    sub edx, '0'
    cmp edx, 9
    ja  3f
    imul rax, rax, 10
    add rax, rdx
    inc rsi
    jmp 2b
3:  test ecx, ecx
    jz  4f
    neg rax
4:  ret

# put_signed: write rax in decimal just before rdi; rdi -> first byte written
put_signed:
    mov r8, rax
    test rax, rax
    jns 1f
    neg rax
1:  mov ecx, 10
2:  xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz 2b
    test r8, r8
    jns 3f
    dec rdi
    mov byte ptr [rdi], '-'
3:  ret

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
    jmp die
not_fixed:
    lea rsi, [rip + msg_none]
    mov edx, msg_none_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
