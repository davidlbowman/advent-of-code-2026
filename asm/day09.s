# Advent of Code 2026 - Day 9
# Part 1: cells fixed by local rules alone.
# Part 2: the same, plus "it is one single loop".
#
# Every edge between two cells is yes, no or unknown. The only local rule: a cell has
# exactly two yes edges (a wall: none), so
#     two yes -> the rest are no          two no -> the rest are yes
# Edges are kept as bit rows, so one step applies the rule to a whole row of cells.
# Each row is run until it settles, and rows are swept down and up while any changes.
#
# Part 2 continues from there one cell at a time. The yes edges form paths; an edge
# joining the two ends of the same path would close a loop too early, so it is a no
# (unless the path already covers everything). For that, each path end stores where
# the other end is, which joining two paths keeps up to date in constant time.
.include "lib.inc"

.equ MAXSIDE, 254
# edge row: the edges above each cell, and to the right of each cell
.equ ABOVE_Y, 0
.equ ABOVE_N, 32
.equ RIGHT_Y, 64
.equ RIGHT_N, 96
.equ ROW, 128
.equ CELL0, 32                       # cell bytes start here, so 0 is never a cell

.bss
.balign 4096
rows:    .skip (MAXSIDE + 3) * ROW
dirty:   .skip MAXSIDE + 3
.balign 64
planes:  .skip 256                   # one row: up, right, down, left as yes, then no
.if PART == 2
ends:    .skip 65536 * 2             # path ends found by the scan, then to be checked
.balign 4096
other:   .skip 65536 * 2             # other end of the path that ends here
work:    .skip 65536 * 4             # cells to look at again
step:    .skip 32 * 4                # direction bit -> change of cell, way back in << 16
.endif

.section .rodata
.balign 32
# (c ^ c >> 4) & 15 is different for every character. Bits: yes up 0, right 1, down 2,
# left 3; no << 4.
.macro SHAPES
    .byte 0xf0, 0xf0                 # -, #
    .byte 0x96                       # F
    .byte 0xf0
    .byte 0x3c                       # 7
    .byte 0xf0, 0xf0, 0xf0
    .byte 0xc3                       # L
    .byte 0xf0, 0xf0
    .byte 0xa5                       # |
    .byte 0x00                       # .
    .byte 0xf0
    .byte 0x69                       # J
    .byte 0x5a                       # -
.endm
shapes:  SHAPES
         SHAPES
low4:    .fill 32, 1, 15
spread:  .fill 8, 1, 0
         .fill 8, 1, 1
         .fill 8, 1, 2
         .fill 8, 1, 3
select:  .rept 4
         .quad 0x8040201008040201
         .endr
bit0:    .quad 1, 0, 0, 0
costs:   .rept 2                     # by yes bits; 0 unless there are two
         .byte 0, 0, 0, 11, 0, 2, 5, 0, 0, 13, 3, 0, 7, 0, 0, 0
         .endr
columns: .set k, 0
         .rept 256
         .byte k
         .set k, k + 1
         .endr
walls:   .fill 32, 1, '#'
ones16:  .fill 16, 2, 1
.if PART == 2
# what a cell's edges imply: edges to set in the low bits, bit 7 if they become yes
implied: .set b, 0
         .rept 256
         .set yes, (b & 1) + (b >> 1 & 1) + (b >> 2 & 1) + (b >> 3 & 1)
         .set no, (b >> 4 & 1) + (b >> 5 & 1) + (b >> 6 & 1) + (b >> 7 & 1)
         .set open, ~(b | b >> 4) & 15
         .if open && yes == 2
         .byte open
         .elseif open && no == 2
         .byte open | 128
         .else
         .byte 0
         .endif
         .set b, b + 1
         .endr
.endif

# whole-row shifts by one column; ymm15 = 0
.macro TO_RIGHT out, in, tmp, first=ymm15  # bit c -> c + 1, bit 0 from \first
    vpsrlq \tmp, \in, 63
    vpermq \tmp, \tmp, 0x90
    vpblendd \tmp, \tmp, \first, 3
    vpaddq \out, \in, \in
    vpor \out, \out, \tmp
.endm
.macro TO_LEFT out, in, tmp          # bit c -> c - 1
    vpsllq \tmp, \in, 63
    vpermq \tmp, \tmp, 0x39
    vpblendd \tmp, \tmp, ymm15, 0xc0
    vpsrlq \out, \in, 1
    vpor \out, \out, \tmp
.endm

BEGIN
    # ---- size: r12 = width, r13 = height ----
    xor r12d, r12d
1:  cmp byte ptr [rsi + r12], 10
    je  2f
    inc r12d
    cmp r12d, MAXSIDE
    jbe 1b
    jmp too_big
2:  test r12d, r12d
    jz  bad_input
    lea rax, [rbp + 1]               # the last newline is optional
    lea ecx, [r12 + 1]
    xor edx, edx
    div rcx
    mov r13d, eax
    cmp r13d, MAXSIDE
    ja  too_big
    test r13d, r13d
    jz  bad_input

    # ---- characters to edge rows ----
    vpxor xmm15, xmm15, xmm15
    vpcmpeqd ymm14, ymm14, ymm14
    # ymm13 = columns past the width
    vmovdqa [planes], ymm14
    mov eax, r12d
    shr eax, 6
    mov ecx, r12d
    mov rdx, -1
    shlx rdx, rdx, rcx
    mov [planes + rax * 8], rdx
3:  dec eax
    js  4f
    mov qword ptr [planes + rax * 8], 0
    jmp 3b
4:  vmovdqa ymm13, [planes]
    vmovdqa ymm12, [shapes]
    vmovdqa ymm11, [low4]
    vmovdqa ymm10, [bit0]
    lea r14d, [r12 + 31]
    shr r14d, 5                      # r14 = 32-byte chunks per row
    mov edi, offset rows
    vmovdqa [rdi + ABOVE_N], ymm14
    mov ebx, r13d
    xor r15d, r15d                   # walls
read_row:
    xor ecx, ecx
    mov r9d, r12d
5:  mov eax, ecx
    shl eax, 5
    vmovdqu ymm0, [rsi + rax * 1]
.if PART == 2
    vpcmpeqb ymm1, ymm0, [walls]
    vpmovmskb eax, ymm1
    cmp r9d, 32
    jae 6f
    bzhi eax, eax, r9d
6:  popcnt eax, eax
    add r15d, eax
    sub r9d, 32
.endif
    vpsrlw ymm1, ymm0, 4
    vpxor ymm0, ymm0, ymm1
    vpand ymm0, ymm0, ymm11
    vpshufb ymm0, ymm12, ymm0
.irp k, 7, 6, 5, 4, 3, 2, 1, 0
    vpmovmskb eax, ymm0
    mov [planes + \k * 32 + rcx * 4], eax
  .if \k
    vpaddb ymm0, ymm0, ymm0
  .endif
.endr
    inc ecx
    cmp ecx, r14d
    jb  5b
    lea rsi, [rsi + r12 + 1]
    vpandn ymm0, ymm13, [planes]
    vpor ymm0, ymm0, [rdi + ABOVE_Y]
    vmovdqa [rdi + ABOVE_Y], ymm0
    vpor ymm0, ymm13, [planes + 4 * 32]
    vpor ymm0, ymm0, [rdi + ABOVE_N]
    vmovdqa [rdi + ABOVE_N], ymm0
    vpandn ymm0, ymm13, [planes + 2 * 32]
    vmovdqa [rdi + ROW + ABOVE_Y], ymm0
    vpor ymm0, ymm13, [planes + 6 * 32]
    vmovdqa [rdi + ROW + ABOVE_N], ymm0
    vpandn ymm0, ymm13, [planes + 3 * 32]
    TO_LEFT ymm1, ymm0, ymm2
    vpandn ymm0, ymm13, [planes + 1 * 32]
    vpor ymm0, ymm0, ymm1
    vmovdqa [rdi + RIGHT_Y], ymm0
    vpor ymm0, ymm13, [planes + 7 * 32]
    TO_LEFT ymm1, ymm0, ymm2
    vpor ymm0, ymm13, [planes + 5 * 32]
    vpor ymm0, ymm0, ymm1
    vmovdqa [rdi + RIGHT_N], ymm0
    add rdi, ROW
    dec ebx
    jnz read_row
    vmovdqa [rdi + ABOVE_N], ymm14   # nothing below the last row

    # ---- local rules ----
    mov edi, offset dirty + 1
    mov ecx, r13d
    mov al, 1
    rep stosb
    mov ebx, 1                       # row, counted from 1
    mov r8d, 1                       # direction
    xor r9d, r9d                     # did this sweep find a dirty row?
sweep:
    cmp byte ptr [dirty + rbx], 0
    je  row_done
    mov byte ptr [dirty + rbx], 0
    inc r9d
    mov edi, ebx
    shl edi, 7
    add edi, offset rows - ROW
    vmovdqa ymm0, [rdi + ABOVE_Y]
    vmovdqa ymm1, [rdi + ABOVE_N]
    vmovdqa ymm2, [rdi + ROW + ABOVE_Y]
    vmovdqa ymm3, [rdi + ROW + ABOVE_N]
    vmovdqa ymm4, [rdi + RIGHT_Y]
    vmovdqa ymm5, [rdi + RIGHT_N]
settle:
    TO_RIGHT ymm6, ymm4, ymm8        # left yes
    TO_RIGHT ymm7, ymm5, ymm8, ymm10 # left no
    vpor ymm8, ymm0, ymm2            # ymm8 = at least two yes
    vpor ymm9, ymm4, ymm6
    vpand ymm8, ymm8, ymm9
    vpand ymm9, ymm0, ymm2
    vpor ymm8, ymm8, ymm9
    vpand ymm9, ymm4, ymm6
    vpor ymm8, ymm8, ymm9
    vpor ymm9, ymm1, ymm3            # ymm9 = at least two no
    vpor ymm11, ymm5, ymm7
    vpand ymm9, ymm9, ymm11
    vpand ymm11, ymm1, ymm3
    vpor ymm9, ymm9, ymm11
    vpand ymm11, ymm5, ymm7
    vpor ymm9, ymm9, ymm11
    vpandn ymm6, ymm6, ymm8          # new no to the left
    vpandn ymm7, ymm7, ymm9          # new yes to the left
    TO_LEFT ymm11, ymm6, ymm12
    TO_LEFT ymm6, ymm7, ymm12
    vpandn ymm12, ymm4, ymm8         # new no to the right
    vpandn ymm7, ymm5, ymm9
    vpor ymm11, ymm11, ymm12
    vpor ymm6, ymm6, ymm7
    vpandn ymm12, ymm5, ymm11        # really new?
    vpandn ymm7, ymm4, ymm6
    vpor ymm5, ymm5, ymm11
    vpor ymm4, ymm4, ymm6
    vpor ymm7, ymm7, ymm12
    vptest ymm7, ymm7
    jnz settle
    vmovdqa [rdi + RIGHT_Y], ymm4
    vmovdqa [rdi + RIGHT_N], ymm5
.irp k, 0, 1                         # edges above, then below
  .if \k == 0
    vpandn ymm4, ymm0, ymm8
    vpandn ymm5, ymm1, ymm9
    vpor ymm6, ymm1, ymm4
    vpor ymm7, ymm0, ymm5
    vpandn ymm11, ymm1, ymm4
    vpandn ymm12, ymm0, ymm5
  .else
    vpandn ymm4, ymm2, ymm8
    vpandn ymm5, ymm3, ymm9
    vpor ymm6, ymm3, ymm4
    vpor ymm7, ymm2, ymm5
    vpandn ymm11, ymm3, ymm4
    vpandn ymm12, ymm2, ymm5
  .endif
    vmovdqa [rdi + \k * ROW + ABOVE_N], ymm6
    vmovdqa [rdi + \k * ROW + ABOVE_Y], ymm7
    vpor ymm11, ymm11, ymm12
    xor eax, eax
    vptest ymm11, ymm11
    setnz al
    or  [dirty + rbx - 1 + 2 * \k], al
.endr
row_done:
    add ebx, r8d
    lea eax, [rbx - 1]
    cmp eax, r13d
    jb  sweep
    neg r8d                          # turn round
    add ebx, r8d
    mov byte ptr [dirty], 0
    mov byte ptr [dirty + r13 + 1], 0
    test r9d, r9d
    mov r9d, 0
    jnz sweep

    # ---- edge rows to a byte per cell, over the input: yes bits, no bits << 4 ----
    shl r14d, 5                      # r14 = bytes per row
    mov eax, r14d
    imul eax, r13d
    cmp eax, 65536 - CELL0
    ja  too_big
    mov esi, offset rows
    lea rdi, [rip + buf + CELL0]
    vmovdqa ymm8, [spread]
    vmovdqa ymm9, [select]
.if PART == 2
    mov r11d, offset ends
    mov r10d, CELL0
    vmovdqa ymm11, [low4]
    vmovdqa ymm12, [degree]
.endif
    mov ebx, r13d
expand_row:
    vmovdqa ymm0, [rsi + RIGHT_Y]
    TO_RIGHT ymm1, ymm0, ymm2
    vmovdqa [planes], ymm1
    vmovdqa ymm0, [rsi + RIGHT_N]
    TO_RIGHT ymm1, ymm0, ymm2, ymm10
    vmovdqa [planes + 32], ymm1
    xor ecx, ecx
expand_chunk:
    vpxor xmm0, xmm0, xmm0
.macro PLANE from, bit
    vpbroadcastd ymm1, [\from + rcx]
    vpshufb ymm1, ymm1, ymm8
    vpand ymm1, ymm1, ymm9
    vpcmpeqb ymm1, ymm1, ymm9
    vpaddb ymm0, ymm0, ymm0
    vpsubb ymm0, ymm0, ymm1
.endm
.if PART == 2
    PLANE planes + 32
    PLANE rsi + ROW + ABOVE_N
    PLANE rsi + RIGHT_N
    PLANE rsi + ABOVE_N
.endif
    PLANE planes
    PLANE rsi + ROW + ABOVE_Y
    PLANE rsi + RIGHT_Y
    PLANE rsi + ABOVE_Y
    vmovdqu [rdi + rcx * 8], ymm0
.if PART == 2                        # list the cells with fewer than two yes
    vpand ymm1, ymm0, ymm11
    vpshufb ymm1, ymm12, ymm1        # top bit: one yes; next: none
    vpmovmskb edx, ymm1
    vpaddb ymm1, ymm1, ymm1
    vpmovmskb eax, ymm1
    vpcmpeqb ymm2, ymm0, [all_no]
    vpmovmskb r8d, ymm2
    andn eax, r8d, eax
    lea r9d, [r10 + rcx * 8]
7:  test edx, edx
    jz  8f
    tzcnt r8d, edx
    blsr edx, edx
    add r8d, r9d
    mov [r11], r8w
    add r11, 2
    jmp 7b
8:  test eax, eax                    # an untouched cell is a path of its own
    jz  9f
    tzcnt r8d, eax
    blsr eax, eax
    add r8d, r9d
    mov [other + r8 * 2], r8w
    jmp 8b
9:
.endif
    add ecx, 4
    lea eax, [rcx * 8]
    cmp eax, r14d
    jb  expand_chunk
    add rdi, r14
.if PART == 2
    add r10d, r14d
.endif
    add rsi, ROW
    dec ebx
    jnz expand_row

.if PART == 2
    jmp one_loop
score:
.endif
    # ---- sum of cost * (1000 * column + row + 1) over solved cells ----
    lea rsi, [rip + buf + CELL0]
    vmovdqa ymm4, [costs]
    vmovdqa ymm5, [low4]
    vmovdqa ymm6, [ones16]
    vpxor xmm15, xmm15, xmm15
    mov ebx, 1
    xor r10d, r10d                   # answer
score_row:
    vpxor xmm0, xmm0, xmm0           # costs
    vpxor xmm1, xmm1, xmm1           # costs * column
    xor ecx, ecx
10: vpand ymm2, ymm5, [rsi + rcx]
    vpshufb ymm2, ymm4, ymm2
    vpsadbw ymm3, ymm2, ymm15
    vpaddq ymm0, ymm0, ymm3
    vmovdqa ymm3, [columns + rcx]
    vpmaddubsw ymm3, ymm3, ymm2
    vpmaddwd ymm3, ymm3, ymm6
    vpaddd ymm1, ymm1, ymm3
    add ecx, 32
    cmp ecx, r14d
    jb  10b
    add rsi, r14
    vextracti128 xmm2, ymm0, 1
    vpaddq xmm0, xmm0, xmm2
    vpshufd xmm2, xmm0, 0x4e
    vpaddq xmm0, xmm0, xmm2
    vmovd eax, xmm0
    imul eax, ebx
    add r10, rax
    vextracti128 xmm2, ymm1, 1
    vpaddd xmm1, xmm1, xmm2
    vpshufd xmm2, xmm1, 0x4e
    vpaddd xmm1, xmm1, xmm2
    vpshufd xmm2, xmm1, 0xb1
    vpaddd xmm1, xmm1, xmm2
    vmovd eax, xmm1
    imul rax, rax, 1000
    add r10, rax
    inc ebx
    cmp ebx, r13d
    jbe score_row
    mov rax, r10
    jmp print_u64

.if PART == 2
.section .rodata
.balign 32
degree:  .rept 2                     # by yes bits: 0x80 if one, 0x40 if none
         .byte 0x40, 0x80, 0x80, 0, 0x80, 0, 0, 0, 0x80, 0, 0, 0, 0, 0, 0, 0
         .endr
all_no:  .fill 32, 1, 0xf0
.text
one_loop:
    # ---- pair up the path ends: six walkers at a time ----
    # walker = cell | way in << 16; a retired one (way in = 16) circles on cell 0
    mov dword ptr [step + 2 * 4], 1 + (8 << 16)
    mov dword ptr [step + 8 * 4], 0x10000 * 2 - 1
    lea eax, [r14 + (1 << 16)]
    mov [step + 4 * 4], eax
    mov eax, 4 << 16
    sub eax, r14d
    mov [step + 1 * 4], eax
    mov dword ptr [step + 16 * 4], 16 << 16
    mov byte ptr [buf], 0
    mov [rsp - 40], r12
    mov [rsp - 48], r13
    mov [rsp - 56], r14
    mov [rsp - 64], r15
    mov esi, offset ends             # next end to start from
    mov r9d, 6                       # walkers left

.macro START w, wd
11: cmp rsi, r11
    jae 12f
    movzx \wd, word ptr [rsi]
    add rsi, 2
    cmp word ptr [other + \w * 2], 0
    jne 11b                          # reached from the other side
    mov [rsp - 16 - WALKER * 4], \wd
    jmp 13f
12: mov \wd, 16 << 16
    dec r9d
13:
.endm
    .set WALKER, 0
.irp r, r8, r10, r12, r13, r14, r15
    START \r, \r\()d
    .set WALKER, WALKER + 1
.endr
    test r9d, r9d
    jz  walked
.balign 32
walk:
    .set WALKER, 0
.irp r, r8, r10, r12, r13, r14, r15
    movzx eax, \r\()w
    mov ecx, \r\()d
    shr ecx, 16
    movzx edx, byte ptr [buf + rax]
    and edx, 15
    xor edx, ecx                     # the way on
    jz  14f
    add eax, [step + rdx * 4]
    mov \r\()d, eax
    .subsection 1
14: mov ecx, [rsp - 16 - WALKER * 4] # an end: note both
    mov [other + rcx * 2], ax
    mov [other + rax * 2], cx
    START \r, \r\()d
    jmp 15f
    .previous
15:
    .set WALKER, WALKER + 1
.endr
    test r9d, r9d
    jnz walk
walked:
    mov r12, [rsp - 40]
    mov r13, [rsp - 48]
    mov r14, [rsp - 56]
    mov r15, [rsp - 64]

    # ---- cells, and yes edges so far ----
    mov eax, r12d
    imul eax, r13d
    sub eax, r15d
    dec eax                          # yes edges when one path covers every cell
    mov r15d, eax
    mov ecx, r13d
    mov esi, offset rows
16: 
.irp k, 0, 8, 16, 24, 64, 72, 80, 88
    popcnt rax, [rsi + \k]
    sub r15d, eax                    # r15 = joins still allowed before that
.endr
    add rsi, ROW
    dec ecx
    jnz 16b

    # r11 = end of the ends still to check, r10 = top of the work stack
    push r13
    mov r10d, offset work
    mov r13d, r14d
    neg r13d                         # r13, r14 = cell above, below
check:
    cmp r11, offset ends
    je  checked
    sub r11, 2
    movzx esi, word ptr [r11]        # a path end, or what used to be one
    movzx edi, word ptr [other + rsi * 2]
    mov eax, edi
    sub eax, esi
    mov ecx, 1                       # right
    cmp eax, 1
    je  17f
    mov ecx, 3                       # left
    cmp eax, -1
    je  17f
    mov ecx, 2                       # down
    cmp eax, r14d
    je  17f
    xor ecx, ecx                     # up
    cmp eax, r13d
    jne check
17: movzx eax, byte ptr [buf + rsi]
    mov edx, eax
    shr edx, 4
    or  eax, edx
    bt  eax, ecx
    jc  check                        # known
    test r15d, r15d
    jz  check                        # this edge completes the loop
    mov eax, 16
    shl eax, cl
    or  [buf + rsi], al
    xor ecx, 2
    mov eax, 16
    shl eax, cl
    or  [buf + rdi], al
    mov [r10], esi
    mov [r10 + 4], edi
    add r10, 8

look:                                # apply the local rule until nothing is left
    sub r10, 4
    mov esi, [r10]
    movzx edx, byte ptr [buf + rsi]
    movzx edx, byte ptr [implied + rdx]
    test edx, edx
    jz  look_next
.macro NEIGHBOUR k, there            # edge \k of cell rsi; \there = the cell across
    test dl, 1 << \k
    jz  18f
    lea edi, [rsi + \there]
    test dl, dl
    js  19f
    or  byte ptr [buf + rsi], 16 << \k
    or  byte ptr [buf + rdi], 16 << (\k ^ 2)
    mov [r10], edi
    add r10, 4
    jmp 18f
19: or  byte ptr [buf + rsi], 1 << \k
    or  byte ptr [buf + rdi], 1 << (\k ^ 2)
    mov [r10], edi
    add r10, 4
    movzx eax, word ptr [other + rsi * 2]  # join the two paths
    movzx ecx, word ptr [other + rdi * 2]
    mov [other + rax * 2], cx
    mov [other + rcx * 2], ax
    mov [r11], ax
    add r11, 2
    dec r15d
18:
.endm
    NEIGHBOUR 0, r13
    NEIGHBOUR 1, 1
    NEIGHBOUR 2, r14
    NEIGHBOUR 3, -1
look_next:
    cmp r10, offset work
    jne look
    jmp check
checked:
    pop r13
    jmp score
.endif
