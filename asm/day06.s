# Advent of Code 2026 - Day 6
# Part 1: the light in the middle of the square grid.
# Part 2: where a light ends up once lights 1, 2 and 3
# are placed.   extra arguments: [x1,y1 x2,y2 x3,y3 target]
#
# No search needed: rebuild the grid row by row. Each light's (up to 4) neighbours sit
# in one qword as 16-bit ids, so their XOR is cheap, and
#     below = XOR(neighbours of u) ^ left ^ right ^ above.
# Only the first row needs a walk: start at a corner and stay on lights with fewer
# than four neighbours. Part 1 only computes the cone of cells above the middle.
#
# Links are read off a bitmap of separators, so all numbers are converted without
# waiting for the previous one to be measured. Each link is listed once in the input.
.include "lib.inc"

.bss
.balign 4096
adj:    .skip 65536 * 8              # neighbours, newest in the low word; 0 = none
grid0:  .skip 1024                   # the (empty) row above the first
grid:   .skip 512 * 1024             # ids, rows of n + 1 words, last one 0

.section .rodata
.balign 32
zero:   .fill 32, 1, '0'
default_target: .quad 47, 30, 29, 59, 56, 35, 2026

.macro XOR_OF_NEIGHBOURS reg, tmp    # result in the low word
    mov \tmp, \reg
    shr \tmp, 32
    xor \reg, \tmp
    mov \tmp, \reg
    shr \tmp, 16
    xor \reg, \tmp
.endm

BEGIN
    cmp byte ptr [rsi + rbp - 1], 10
    je  1f
    mov byte ptr [rsi + rbp], 10
    inc rbp
1:  vmovdqa ymm2, [rip + zero]
    mov rdi, rsi                     # block
    lea r8, [rsi + rbp]              # end
    lea r9, [rip + adj]
    xor r10d, r10d                   # id before the '-'
    xor r11d, r11d                   # nonzero once anything is malformed
.balign 32
block:
    vpcmpgtb ymm0, ymm2, [rdi]
    vpcmpgtb ymm1, ymm2, [rdi + 32]
    vpmovmskb ebx, ymm0
    vpmovmskb eax, ymm1
    shl rax, 32
    or  rbx, rax
    mov rax, r8
    sub rax, rdi
    cmp rax, 64
    jae 2f
    bzhi rbx, rbx, rax               # zeros past the end are not separators
2:  test rbx, rbx
    jz  block_next
number:                              # rsi = first digit
    tzcnt rcx, rbx
    add rcx, rdi                     # separator
    mov eax, esi
    sub eax, ecx
    lea edx, [rax + 4]               # -length + 4: 0..3
    or  r11d, edx                    # (checked against 3 at the end)
    shl edx, 3
    mov eax, [rcx - 4]
    shrx eax, eax, edx               # drop what precedes the number
    shlx eax, eax, edx
    and eax, 0x0f0f0f0f
    imul eax, eax, 2561
    shr eax, 8
    and eax, 0x00ff00ff
    imul eax, eax, 6553601
    shr eax, 16                      # id
    xor edx, edx
    xor r12d, r12d
    cmp byte ptr [rcx], '-'
    cmovne edx, eax                  # link r10 - rax; or 0 - 0, which changes nothing
    cmovne r12d, r10d
    cmove r10d, eax
    mov r13, [r9 + r12 * 8]
    mov r14, r13
    shl r13, 16
    or  r13, rdx
    mov [r9 + r12 * 8], r13
    shr r14, 48                      # a fifth neighbour
    shl r14d, 2
    or  r11d, r14d
    mov r13, [r9 + rdx * 8]
    mov r14, r13
    shl r13, 16
    or  r13, r12
    mov [r9 + rdx * 8], r13
    shr r14, 48
    shl r14d, 2
    or  r11d, r14d
    lea rsi, [rcx + 1]
    blsr rbx, rbx
    jnz number
block_next:
    add rdi, 64
    cmp rdi, r8
    jb  block
    test r11d, -4
    jnz bad_input
    cmp qword ptr [r9], 0            # ids start at 1
    jne bad_input

    # ---- first corner: exactly two neighbours ----
    xor eax, eax
3:  inc eax
    cmp eax, 65536
    jae bad_input
    mov rdx, [r9 + rax * 8]
    test edx, 0xffff0000
    jz  3b
    shr rdx, 32
    jnz 3b

    # ---- first row: r8 = its first cell, rcx = n ----
    lea r8, [rip + grid]
    mov [r8], ax
    mov ecx, 1
    movzx edx, word ptr [r9 + rax * 8]
walk:                                # rax = previous, rdx = current
    mov [r8 + rcx * 2], dx
    inc ecx
    cmp ecx, 510
    ja  too_big
    mov rsi, [r9 + rdx * 8]
    mov rdi, rsi
    shr rdi, 32
    jz  row_done                     # the next corner
4:  test esi, 0xffff                 # edge light: one of three
    jz  bad_input
    movzx edi, si
    shr rsi, 16
    cmp edi, eax
    je  4b
    cmp word ptr [r9 + rdi * 8 + 6], 0
    jne 4b                           # four neighbours: points inwards
    mov eax, edx
    mov edx, edi
    jmp walk
row_done:

.if PART == 1
    test ecx, 1
    jz  bad_input                    # no middle light
    lea r15, [rcx + rcx + 2]         # bytes per row
    shr ecx, 1                       # half
    jz  middle_done
    lea r12, [r8 + 2]                # first cell of the cone, row 0
    lea r13d, [rcx + rcx - 1]        # cells in the next row of the cone
cone_row:
    mov r14, r12
    mov ebx, r13d
    mov r10, r12
    sub r10, r15                     # row above
cone_cell:
    movzx eax, word ptr [r14]
    mov rax, [r9 + rax * 8]
    XOR_OF_NEIGHBOURS rax, rdx
    xor ax, [r14 - 2]
    xor ax, [r14 + 2]
    xor ax, [r10]
    mov [r14 + r15], ax
    add r14, 2
    add r10, 2
    dec ebx
    jnz cone_cell
    lea r12, [r12 + r15 + 2]
    sub r13d, 2
    ja  cone_row
    lea r8, [r12 - 2]                # last row had a single cell
middle_done:
    movzx eax, word ptr [r8]
    jmp print_u64

.else
    mov r12d, ecx                    # n
    lea r15, [rcx + rcx + 2]         # bytes per row
    mov r14, r8                      # cell
    lea r13d, [rcx - 1]              # rows to derive
full_row:
    mov ebx, r12d
    mov r10, r14
    sub r10, r15
    test r13d, r13d
    jz  grid_done
    cmp r14, r8
    jne full_cell
    lea r10, [rip + grid0]           # nothing above the first row
full_cell:
    movzx eax, word ptr [r14]
    mov rax, [r9 + rax * 8]
    XOR_OF_NEIGHBOURS rax, rdx
    xor ax, [r14 - 2]
    xor ax, [r14 + 2]
    xor ax, [r10]
    mov [r14 + r15], ax
    add r14, 2
    add r10, 2
    dec ebx
    jnz full_cell
    add r14, 2                       # the 0 between rows
    dec r13d
    jmp full_row
grid_done:

    # ---- targets: defaults, or argv[2..5]; r14 = x1 y1 x2 y2 x3 y3 target ----
    lea r14, [rip + default_target]
    cmp dword ptr [rsp], 6
    jb  5f
    mov rbx, rsp
    sub rsp, 64
    mov r14, rsp
    mov rdi, rsp
.irp arg, 24, 32, 40, 48
    mov rsi, [rbx + \arg]
    call unsigned
    mov [rdi], rax
    add rdi, 8
  .if \arg < 48
    call unsigned
    mov [rdi], rax
    add rdi, 8
  .endif
.endr
5:
    # ---- (row, col) of lights 1, 2, 3 and the target ----
    lea r15d, [r12 + 1]
    imul r15d, r12d                  # cells, counting the 0 after each row
    mov eax, 1
    call locate
    mov r10d, eax                    # (r1, c1)
    mov r11d, edx
    mov eax, 2
    call locate
    sub eax, r10d
    sub edx, r11d
    movsxd rbx, eax                  # u = g2 - g1
    movsxd rbp, edx
    mov eax, 3
    call locate
    sub eax, r10d
    sub edx, r11d
    movsxd r9, eax                   # v = g3 - g1
    movsxd r13, edx
    mov rax, [r14 + 48]
    cmp rax, 65535
    ja  bad_input
    test eax, eax
    jz  bad_input
    call locate
    sub eax, r10d
    sub edx, r11d
    movsxd rsi, eax                  # p = g - g1
    movsxd rdi, edx

    # ---- p = a u + b v, so the target is t1 + a (t2 - t1) + b (t3 - t1) ----
    mov rcx, rbx                     # det = ux vy - uy vx
    imul rcx, r13
    mov rax, rbp
    imul rax, r9
    sub rcx, rax
    jz  bad_input                    # lights 1, 2, 3 in a line
    mov r10, rsi                     # a det = px vy - py vx
    imul r10, r13
    mov rax, rdi
    imul rax, r9
    sub r10, rax
    mov r11, rbx                     # b det = ux py - uy px
    imul r11, rdi
    mov rax, rbp
    imul rax, rsi
    sub r11, rax
.irp k, 0, 8
    mov r8, [r14 + \k]
    mov rax, [r14 + 16 + \k]
    sub rax, r8
    imul rax, r10
    mov rdx, [r14 + 32 + \k]
    sub rdx, r8
    imul rdx, r11
    add rax, rdx
    cqo
    idiv rcx
    test rdx, rdx
    jnz bad_input                    # not on whole coordinates
    add rax, r8
  .if \k == 0
    mov rbx, rax
  .endif
.endr
    mov rdx, rax
    mov rax, rbx
    jmp print_xy

# id eax -> row eax, col edx. r8 = grid, r12 = n, r15 = cells including the 0s.
locate:
    vmovd xmm0, eax
    vpbroadcastw ymm0, xmm0
    xor ecx, ecx
6:  vpcmpeqw ymm1, ymm0, [r8 + rcx * 2]
    vpmovmskb eax, ymm1
    test eax, eax
    jnz 7f
    add ecx, 16
    cmp ecx, r15d
    jb  6b
    jmp bad_input
7:  tzcnt eax, eax
    shr eax, 1
    add eax, ecx
    xor edx, edx
    lea ecx, [r12 + 1]
    div ecx
    ret

unsigned:                            # digits at rsi -> rax; rsi past the terminator
    xor eax, eax
8:  movzx edx, byte ptr [rsi]
    inc rsi
    sub edx, '0'
    cmp edx, 9
    ja  9f
    lea rax, [rax + rax * 4]
    lea rax, [rdx + rax * 2]
    jmp 8b
9:  ret
.endif
