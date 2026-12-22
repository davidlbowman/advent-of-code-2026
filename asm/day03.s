# Advent of Code 2026 - Day 3
# Part 1: axis-aligned squares of trees.
# Part 2: squares of trees at any rotation.
#
# Let p = (r, c) be the topmost corner of a square and (dr, dc) its edge going down
# and right, dr >= 0, dc >= 1. The other corners are
#     q = (r + dr, c + dc)           in row       r + dr
#     a = (r + dc, c - dr)           in column    c - dr
#     b = (r + dr + dc, c - dr + dc) in diagonal  r - c + 2 dr
# With the trees stored as bit strings along rows, columns and diagonals, fixing p
# and dr turns "every dc" into ANDing three shifted bit strings. Numbering diagonal
# cells by ceil((row + col) / 2) keeps all three shift counts constant for a given p.
# Part 1 is the dr = 0 case alone.
#
# The row string is used as it lies in memory; the other two are shifted by 0-7 bits
# to line up with it. Shifting whole 64-bit lanes loses up to 7 bits per lane, which a
# second load one byte further on puts back.
.include "lib.inc"

.equ MAXD, 160                       # largest side; bits 0-191 of a load are used
.equ STR, 48                          # bytes per bit string

.bss
.balign 64
rows:   .skip MAXD * STR
cols:   .skip MAXD * STR
diags:  .skip MAXD * 2 * STR

.section .rodata
.balign 32
usable: .quad -1, -1, -1, 0
hash:   .fill 32, 1, '#'

BEGIN
    # ---- shape: r12 = width, r13 = rows ----
    xor r12d, r12d
1:  cmp byte ptr [rsi + r12], 10
    je  2f
    inc r12
    cmp r12, rbp
    jb  1b
2:  lea rax, [rbp + 1]
    lea rcx, [r12 + 1]
    xor edx, edx
    div rcx
    mov r13, rax
    cmp r12, MAXD
    ja  too_big
    cmp r13, MAXD
    ja  too_big

    # ---- bit strings ----
    lea rdi, [rip + rows]
    lea r14, [rip + cols]
    vmovdqa ymm7, [rip + hash]
    xor r8d, r8d                     # r
    # r15 = &diags[r - c + W - 1] for c = 0
    imul eax, r12d, STR
    lea r15, [rip + diags - STR]
    add r15, rax
build_row:
    xor r9d, r9d                     # first column of the chunk
build_chunk:
    vpcmpeqb ymm0, ymm7, [rsi + r9]
    vpmovmskb eax, ymm0
    mov edx, r12d                    # drop bits past the end of the row
    sub edx, r9d
    cmp edx, 32
    jae 3f
    bzhi eax, eax, edx
3:  mov ecx, r9d
    shr ecx, 3
    mov [rdi + rcx], eax
    test eax, eax
    jz  5f
4:  tzcnt ecx, eax
    blsr eax, eax
    add ecx, r9d                     # c
    lea edx, [rcx + rcx * 2]
    shl edx, 4                       # c * STR
    lea r10, [r14 + rdx]
    bts dword ptr [r10], r8d         # cols[c] bit r
    mov r10, r15
    sub r10, rdx
    lea edx, [r8 + rcx + 1]
    shr edx, 1
    bts dword ptr [r10], edx         # diags[r - c + W - 1] bit ceil((r + c) / 2)
    test eax, eax
    jnz 4b
5:  add r9d, 32
    cmp r9d, r12d
    jb  build_chunk
    lea rsi, [rsi + r12 + 1]
    add rdi, STR
    add r15, STR
    inc r8d
    cmp r8d, r13d
    jb  build_row

    # ---- count ----
    vmovdqa ymm10, [rip + usable]
    mov r14d, 8
    xor r15d, r15d                   # squares
    xor r8d, r8d                     # r
count_row:
    xor r9d, r9d
count_chunk:
    imul eax, r8d, STR
    lea rsi, [rip + rows]
    add rsi, rax
    mov ecx, r9d
    shr ecx, 3
    mov ebx, [rsi + rcx]             # trees left in this chunk
    test ebx, ebx
    jz  next_chunk
tree:
    tzcnt ecx, ebx
    blsr ebx, ebx
    add ecx, r9d                     # c
    lea eax, [rcx + 1]               # row string from column c + 1 (dc = 1)
    mov ebp, eax
    and ebp, 7                       # its bit phase; the others are shifted to match
    shr eax, 3
    lea rdi, [rsi + rax]
    shlx rax, r14, rbp               # mask off the bits before dc = 1
    shr rax, 3
    neg rax
    vmovq xmm6, rax
    vpblendd ymm6, ymm10, ymm6, 3
    lea edx, [r8 + 1]                # column string from row r + 1
    sub edx, ebp
    mov eax, edx
    and eax, 7
    sar edx, 3
    movsxd rdx, edx
    vmovd xmm2, eax
    xor eax, 7
    inc eax
    vmovd xmm3, eax
    imul eax, ecx, STR
    lea r10, [rip + cols]
    add r10, rax
    add r10, rdx
    lea edx, [r8 + rcx + 1]          # diagonal string
    shr edx, 1
    inc edx
    sub edx, ebp
    mov eax, edx
    and eax, 7
    sar edx, 3
    movsxd rdx, edx
    vmovd xmm4, eax
    xor eax, 7
    inc eax
    vmovd xmm5, eax
    mov eax, r8d
    sub eax, ecx
    lea eax, [rax + r12 - 1]
    imul eax, eax, STR
    lea r11, [rip + diags]
    add r11, rax
    add r11, rdx
.if PART == 2
    mov edx, r13d                    # dr runs to min(c, rows - 2 - r)
    sub edx, r8d
    sub edx, 2
    js  no_room
    cmp ecx, edx
    cmova ecx, edx
.balign 32
.endif
edge:
    vmovdqu ymm0, [r10]
    vmovdqu ymm1, [r10 + 1]
    vpsrlq ymm0, ymm0, xmm2
    vpsllq ymm1, ymm1, xmm3
    vpor ymm0, ymm0, ymm1
    vmovdqu ymm7, [r11]
    vmovdqu ymm8, [r11 + 1]
    vpsrlq ymm7, ymm7, xmm4
    vpsllq ymm8, ymm8, xmm5
    vpor ymm7, ymm7, ymm8
    vpand ymm0, ymm0, [rdi]
    vpand ymm0, ymm0, ymm7
    vptest ymm0, ymm6
    jnz found
.if PART == 2
edge_next:
    add rdi, STR
    sub r10, STR
    add r11, 2 * STR
    dec ecx
    jns edge
no_room:
.else
tree_done:
.endif
    test ebx, ebx
    jnz tree
next_chunk:
    add r9d, 32
    cmp r9d, r12d
    jb  count_chunk
    inc r8d
    cmp r8d, r13d
    jb  count_row
    mov rax, r15
    jmp print_u64

found:
    vpand ymm0, ymm0, ymm6
    vmovq rax, xmm0
    popcnt rax, rax
    add r15, rax
    vpextrq rax, xmm0, 1
    popcnt rax, rax
    add r15, rax
    vextracti128 xmm0, ymm0, 1
    vmovq rax, xmm0
    popcnt rax, rax
    add r15, rax
.if PART == 2
    jmp edge_next
.else
    jmp tree_done
.endif
