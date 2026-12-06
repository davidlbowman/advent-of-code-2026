# Advent of Code 2026 - Day 6, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Build the grid graph, then recover each light's (row, col) from its BFS
# distances to two adjacent corners. The placement of lights 1, 2, 3 fixes an
# affine map from grid to world; apply it to the target light.
# usage: part2 <input> [x1,y1 x2,y2 x3,y3 target]   (defaults: the puzzle's)

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ,  1 << 20         # max input size
.equ MAXID,  1 << 16         # light IDs must be below this
.equ MAXDEG, 4               # grid lights have at most 4 neighbours

.section .bss
.lcomm buf,    BUFSZ
.lcomm adj,    MAXID * MAXDEG * 4   # adj[id][k], dwords
.lcomm deg,    MAXID                # neighbour count per id (0 = absent)
.lcomm distA,  MAXID * 4            # BFS distance from corner A (-1 = unseen)
.lcomm distB,  MAXID * 4            # BFS distance from corner B
.lcomm queue,  MAXID * 4            # BFS queue of ids
.lcomm tgt,    8 * 7                # x1 y1 x2 y2 x3 y3 target-id
.lcomm grid,   8 * 8                # (r, c) of lights 1, 2, 3, target
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part2 <input-file> [x1,y1 x2,y2 x3,y3 target]\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: light ID too large\n"
.equ msg_big_len, . - msg_big
msg_deg:   .ascii "error: light with more than 4 neighbours\n"
.equ msg_deg_len, . - msg_deg
msg_corner: .ascii "error: need at least two corners\n"
.equ msg_corner_len, . - msg_corner
msg_miss:  .ascii "error: light 1, 2, 3 or target missing\n"
.equ msg_miss_len, . - msg_miss
msg_line:  .ascii "error: lights 1, 2, 3 are collinear\n"
.equ msg_line_len, . - msg_line
msg_frac:  .ascii "error: target lands on non-integer coordinates\n"
.equ msg_frac_len, . - msg_frac
default_tgt: .quad 47, 30, 29, 59, 56, 35, 2026

.section .text
_start:
    cmp qword ptr [rsp], 2           # argc
    jb  usage
    # targets: defaults, or argv[2..5] when given
    lea rsi, [rip + default_tgt]
    lea rdi, [rip + tgt]
    mov ecx, 7
    rep movsq
    cmp qword ptr [rsp], 6
    jb  args_done
    lea rdi, [rip + tgt]
    mov r12d, 2
args_loop:
    mov rsi, [rsp + 8 + r12 * 8]
    call parse_uint
    mov [rdi], rax
    add rdi, 8
    cmp byte ptr [rsi - 1], ','
    jne 1f
    call parse_uint
    mov [rdi], rax
    add rdi, 8
1:  inc r12
    cmp r12, 6
    jb  args_loop
args_done:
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

    # ---- parse "a-b,c,d" lines into adjacency lists ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea r9,  [rip + adj]
    lea r10, [rip + deg]
    xor ecx, ecx                     # current number
    xor edx, edx                     # 1 if inside a number
    mov r12, -1                      # left-hand light of this line (-1 = none)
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
    jae id_too_big
    mov edx, 1
    jmp parse
not_digit:
    add eax, '0'
    test edx, edx
    jz  sep
    cmp eax, '-'
    jne 1f
    mov r12, rcx                     # "a-": remember the left-hand light
    jmp sep
1:  call emit_edge                   # ',' or newline after a neighbour
sep:
    cmp eax, 10
    jne 2f
    mov r12, -1                      # new line
2:  xor ecx, ecx
    xor edx, edx
    jmp parse
parse_end:
    test edx, edx                    # number with no trailing newline
    jz  bfs_all
    call emit_edge

    # ---- corner A = smallest id with 2 neighbours; B = corner nearest A ----
bfs_all:
    xor r12d, r12d
1:  cmp r12, MAXID
    jae no_corners
    cmp byte ptr [r10 + r12], 2
    je  2f
    inc r12
    jmp 1b
2:  mov rdi, r12
    lea r11, [rip + distA]
    call bfs_from
    mov r13, -1                      # B
    mov r14d, -1                     # dist A-B
    xor ecx, ecx
3:  cmp rcx, MAXID
    jae 4f
    cmp byte ptr [r10 + rcx], 2
    jne 5f
    cmp rcx, r12
    je  5f
    mov eax, dword ptr [r11 + rcx * 4]
    cmp eax, r14d
    jae 5f
    mov r14d, eax
    mov r13, rcx
5:  inc rcx
    jmp 3b
4:  test r13, r13
    js  no_corners
    mov rdi, r13
    lea r11, [rip + distB]
    call bfs_from

    # ---- grid (r, c) of lights 1, 2, 3, target ----
    # r = (dA + dB - m) / 2, c = (dA - dB + m) / 2, m = dist(A, B)
    lea r8,  [rip + distA]
    lea r11, [rip + distB]
    lea rdi, [rip + grid]
    lea rsi, [rip + tgt]
    xor ecx, ecx                     # k = 0..3
6:  mov eax, ecx
    inc eax                          # ids 1, 2, 3
    cmp ecx, 3
    jb  7f
    mov rax, [rsi + 48]              # target id
    cmp rax, MAXID
    jae missing
7:  cmp byte ptr [r10 + rax], 0
    je  missing
    movsxd rdx, dword ptr [r8 + rax * 4]    # dA
    movsxd rbx, dword ptr [r11 + rax * 4]   # dB
    lea rax, [rdx + rbx]
    sub rax, r14
    sar rax, 1
    mov [rdi], rax                   # r
    mov rax, rdx
    sub rax, rbx
    add rax, r14
    sar rax, 1
    mov [rdi + 8], rax               # c
    add rdi, 16
    inc ecx
    cmp ecx, 4
    jb  6b
    lea rdi, [rip + grid]

    # ---- affine map: g -> t1 + (a*(t2-t1) + b*(t3-t1)) / det ----
    # u = g2-g1 (r8, r9), v = g3-g1 (r10, r11), p = g-g1 (r12, r13)
    mov rax, [rdi]
    mov rdx, [rdi + 8]
    mov r8,  [rdi + 16]
    sub r8,  rax
    mov r9,  [rdi + 24]
    sub r9,  rdx
    mov r10, [rdi + 32]
    sub r10, rax
    mov r11, [rdi + 40]
    sub r11, rdx
    mov r12, [rdi + 48]
    sub r12, rax
    mov r13, [rdi + 56]
    sub r13, rdx
    mov rbx, r8                      # det = ux*vy - uy*vx
    imul rbx, r11
    mov rax, r9
    imul rax, r10
    sub rbx, rax
    jz  collinear
    mov r14, r12                     # a = px*vy - py*vx
    imul r14, r11
    mov rax, r13
    imul rax, r10
    sub r14, rax
    mov r15, r8                      # b = ux*py - uy*px
    imul r15, r13
    mov rax, r9
    imul rax, r12
    sub r15, rax

    lea rsi, [rip + outbuf + 32]     # output built backwards
    xor edi, edi                     # coordinate: 1 = y, then 0 = x
    inc edi
coord:
    lea rdx, [rip + tgt]
    mov r8, [rdx + rdi * 8]          # t1
    mov r9, [rdx + rdi * 8 + 16]
    sub r9, r8                       # t2 - t1
    mov r10, [rdx + rdi * 8 + 32]
    sub r10, r8                      # t3 - t1
    mov rax, r14
    imul rax, r9
    imul r10, r15
    add rax, r10
    cqo
    idiv rbx
    test rdx, rdx
    jnz non_integer
    add rax, r8
    dec rsi
    mov byte ptr [rsi], 10           # '\n' after y, ',' after x
    test edi, edi
    jnz 8f
    mov byte ptr [rsi], ','
8:  call put_int
    dec edi
    jns coord
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi                     # length
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# put_int: write signed rax in decimal just before rsi; rsi moves back.
put_int:
    push rbx
    mov r9, rax
    test rax, rax
    jns 1f
    neg rax
1:  mov ecx, 10
2:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 2b
    test r9, r9
    jns 3f
    dec rsi
    mov byte ptr [rsi], '-'
3:  pop rbx
    ret

# parse_uint: read digits at rsi; rax = value, rsi = one past the terminator.
parse_uint:
    xor eax, eax
1:  movzx edx, byte ptr [rsi]
    inc rsi
    sub edx, '0'
    cmp edx, 9
    ja  2f
    imul rax, rax, 10
    add rax, rdx
    jmp 1b
2:  ret

# bfs_from: dist[] at r11 gets BFS distances from light rdi (-1 = unreachable).
# uses r9 adj, r10 deg. clobbers rax, rbx, rcx, rdx, rsi, rdi, r8
bfs_from:
    mov r8, rdi
    mov rdi, r11
    mov eax, -1
    mov ecx, MAXID
    rep stosd
    lea rsi, [rip + queue]           # head
    mov rdi, rsi                     # tail
    mov dword ptr [r11 + r8 * 4], 0
    mov dword ptr [rdi], r8d
    add rdi, 4
1:  cmp rsi, rdi
    jae 3f
    mov eax, dword ptr [rsi]
    add rsi, 4
    mov ecx, dword ptr [r11 + rax * 4]
    inc ecx                          # neighbour distance
    mov r8, rax
    shl r8, 4
    add r8, r9                       # &adj[node][0]
    movzx edx, byte ptr [r10 + rax]
2:  test edx, edx
    jz  1b
    dec edx
    mov ebx, dword ptr [r8 + rdx * 4]
    cmp dword ptr [r11 + rbx * 4], -1
    jne 2b
    mov dword ptr [r11 + rbx * 4], ecx
    mov dword ptr [rdi], ebx
    add rdi, 4
    jmp 2b
3:  ret

# emit_edge: link r12 <-> rcx if this line has a left-hand light.
# preserves rax, rcx, rdx, rsi, r8-r10, r12
emit_edge:
    test r12, r12
    js  5f
    mov rdi, r12
    mov rbx, rcx
    call link
    mov rdi, rcx
    mov rbx, r12
    call link
5:  ret

# link: append ebx to adj[rdi] unless already present. clobbers r11, r13
link:
    push rax
    mov r13, rdi
    shl r13, 4
    add r13, r9                      # &adj[rdi][0]
    movzx r11d, byte ptr [r10 + rdi]
    xor eax, eax
6:  cmp eax, r11d
    jae 7f
    cmp dword ptr [r13 + rax * 4], ebx
    je  8f
    inc eax
    jmp 6b
7:  cmp r11d, MAXDEG
    jae too_many
    mov dword ptr [r13 + r11 * 4], ebx
    inc byte ptr [r10 + rdi]
8:  pop rax
    ret

usage:
    lea rsi, [rip + msg_usage]
    mov edx, msg_usage_len
    jmp die
open_failed:
    lea rsi, [rip + msg_open]
    mov edx, msg_open_len
    jmp die
id_too_big:
    lea rsi, [rip + msg_big]
    mov edx, msg_big_len
    jmp die
too_many:
    lea rsi, [rip + msg_deg]
    mov edx, msg_deg_len
    jmp die
no_corners:
    lea rsi, [rip + msg_corner]
    mov edx, msg_corner_len
    jmp die
missing:
    lea rsi, [rip + msg_miss]
    mov edx, msg_miss_len
    jmp die
collinear:
    lea rsi, [rip + msg_line]
    mov edx, msg_line_len
    jmp die
non_integer:
    lea rsi, [rip + msg_frac]
    mov edx, msg_frac_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
