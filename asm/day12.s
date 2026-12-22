# Advent of Code 2026 - Day 12: distance from the west to the east door of
# room T, nine levels deep.
#
# A deployed room is only entered through its four centre doors, so one level of a
# room is a template graph whose cells are the rooms one level down. If the part of a
# template that the doors reach is a tree, the route between two doors is fixed, the
# same at every level; only its length changes:
#     length(route) = steps between cells + sum of the lengths of its pieces
# So: flood each layout and each template once, write every route down as a list of
# (room, door pair) indices, and add those lists up nine times.
#
# The flood proves the tree property. If it fails, or the doors a template connects
# differ from those its layout connects, the slower general solver takes over.
.include "lib.inc"

.if PART != 1
.error "day 12 has only one part"
.endif

.equ MAXN,    32                     # side of a layout or template
.equ MAXROOM, 64
.equ MAXPIECE, 1 << 17
.equ LEVELS,  9
.equ INF,     1 << 60
.equ HEADER,  11                     # length of 'Room "X":' and the blank line

# Shared by layouts and templates; one block of addresses each
.equ STRIDE,  0                      # line length including the newline
.equ START,   4                      # offset from the room's first byte
.equ CELLS,   8                      # cells of doors N, E, S, W (dwords)
.equ BACK,    24                     # cell delta out through each door (dwords)
.equ DOORS,   64                     # per character: which doors lead anywhere

.bss
.balign 4096
layouts: .skip DOORS + 256
templates: .skip DOORS + 256
number:  .skip 256                   # per character: room number
floods:  .skip 16                    # flood number that reached each door, or 0
roomsize: .skip 8
info:    .skip (MAXN + 1) * (MAXN + 1) * 8  # per cell: entry, flood number
lenA:    .skip MAXROOM * 64          # per room and door pair: length at this level
lenB:    .skip MAXROOM * 64          # ... at the next one
routes:  .skip (MAXROOM * 6 + 1) * 8 # index into the above, end of its pieces
queue:   .skip MAXN * MAXN * 4 + 64  # entries: cell, door entered by << 12, depth << 16
pieces:  .skip MAXPIECE * 2          # indices into lenA / lenB
.balign 4096
dist:    .skip (MAXN + 3) * (MAXN + 1) * 32
matrix0: .skip 256 * 128             # general solver: 4x4 lengths per character
matrixA: .skip 256 * 128
matrixB: .skip 256 * 128

.section .rodata
pair:    .byte 0, 0, 1, 2            # two doors -> 0..5
         .byte 0, 0, 3, 4
         .byte 1, 3, 0, 5
         .byte 2, 4, 5, 0

.macro PUSH_IF door, delta           # queue the neighbour if both sides open
    movzx eax, byte ptr [r9 + \delta]
    movzx eax, byte ptr [r11 + DOORS + rax]
  .if \door < 2
    shr eax, 2
  .else
    shl eax, 2
  .endif
    and eax, edx
    shr eax, \door
    and eax, 1
    lea ecx, [r8 + (((\door ^ 2) << 12) + 0x10000) + \delta]
    mov [rdi], ecx
    lea rdi, [rdi + rax * 4]
.endm

# \e = entry -> entry of the cell it was reached from; \x = door used to leave that
.macro PARENT e, x
    mov ecx, \e
    shr ecx, 12
    and ecx, 3
    mov \x, ecx
    xor \x, 2
    and \e, 0xfff
    add \e, [r11 + BACK + rcx * 4]
    mov \e, [info + \e * 8]
.endm

BEGIN
    mov rbx, rsi                     # rbx = current room
    lea r14, [rsi + rbp]             # r14 = end
    mov [input_length], rbp
    mov r11d, offset templates
    mov eax, HEADER
    call measure
    mov r11d, offset layouts
    inc eax
    call measure
    mov [roomsize], eax
    mov byte ptr [layouts + DOORS + '.'], 15

    # ---- layouts: which doors are connected, and lengths at level 0 ----
    xor r13d, r13d                   # room number
    xor r10d, r10d                   # flood number
layout:
    cmp dword ptr [rbx], 0x6d6f6f52  # "Room"
    jne bad_input
    mov eax, [roomsize]
    lea rcx, [rbx + rax - 1]         # the last newline is optional
    cmp rcx, r14
    ja  bad_input
    cmp r13d, MAXROOM
    jae too_big
    mov r11d, offset layouts
    call connect
    mov r15d, r13d
    shl r15d, 6
    add r15d, offset lenA
    xor ebp, ebp                     # doors connected to another
.irp doors, 01, 02, 03, 12, 13, 23
    .equ A, \doors / 10
    .equ B, \doors % 10
    mov eax, [floods + A * 4]
    test eax, eax
    jz  2f
    cmp eax, [floods + B * 4]
    jne 2f
    or  ebp, 1 << A | 1 << B
    mov eax, [layouts + CELLS + A * 4]
    mov edx, [layouts + CELLS + B * 4]
    call tree_distance
    mov [r15], rax
2:  add r15d, 8
.endr
    cmp ebp, 15                      # two separate pairs: a cell may be used twice
    jne 3f
    mov eax, [floods]
    cmp eax, [floods + 4]
    jne general
    cmp eax, [floods + 8]
    jne general
3:  movzx eax, byte ptr [rbx + 6]    # name
    mov [templates + DOORS + rax], bpl
    mov [number + rax], r13b
    vpxor xmm0, xmm0, xmm0           # later, nothing may seem to lead up into the header
    vmovq [rbx], xmm0
    mov byte ptr [rbx + 8], 0
    mov [rbx + 9], al                # (keep the name where a newline was)
    inc r13d
    call next_room
    jb  layout

    # ---- templates: one list of pieces per route ----
    lea rbx, [rip + buf]
    lea r13, [rip + pieces]
    mov r15d, offset routes
template:
    mov r11d, offset templates
    push r15
    call connect
    pop r15
    movzx eax, byte ptr [rbx + 9]
    movzx ebp, byte ptr [number + rax]
    shl ebp, 3                       # index of its first pair
.irp doors, 01, 02, 03, 12, 13, 23
    .equ A, \doors / 10
    .equ B, \doors % 10
    mov eax, [floods + A * 4]
    xor ecx, ecx
    cmp eax, [floods + B * 4]
    sete cl
    neg eax
    sbb eax, eax                     # A is reached at all
    and ecx, eax
    xor eax, eax
    cmp qword ptr [lenA + rbp * 8], 0
    setne al
    cmp eax, ecx                     # must connect what the layout connects
    jne general
    test eax, eax
    jz  5f
    mov [r15], ebp
    mov eax, [templates + CELLS + A * 4]
    mov edx, [templates + CELLS + B * 4]
    mov r8d, A
    mov r9d, B
    call route
    mov [r15 + 4], r13d
    add r15d, 8
5:  inc ebp
.endr
    call next_room
    jb  template

    # ---- nine levels ----
    mov r12d, offset lenA
    mov r14d, offset lenB
    mov ebx, LEVELS
level:
    mov edi, offset routes
    mov esi, offset pieces
6:  mov r8d, [rdi + 4]               # end of its pieces
    mov eax, r8d
    sub eax, esi
    shr eax, 1
    dec rax                          # steps between cells
    xor ecx, ecx
    test al, 1                       # an odd number of pieces?
    jnz 7f
    movzx edx, word ptr [rsi]
    add rax, [r12 + rdx * 8]
    add rsi, 2
    cmp esi, r8d
    je  8f
7:  movzx edx, word ptr [rsi]
    movzx r9d, word ptr [rsi + 2]
    add rax, [r12 + rdx * 8]
    add rcx, [r12 + r9 * 8]
    add rsi, 4
    cmp esi, r8d
    jne 7b
8:  add rax, rcx
    mov edx, [rdi]
    mov [r14 + rdx * 8], rax
    add rdi, 8
    cmp edi, r15d
    jb  6b
    xchg r12, r14
    dec ebx
    jnz level
    movzx eax, byte ptr [number + 'T']
    shl eax, 6
    mov rax, [r12 + rax + 4 * 8]     # east - west
    test rax, rax
    jz  bad_input
    jmp print_u64

# eax = offset of a grid in the first room; fills block r11 except DOORS.
# eax = offset of the line after it. Clobbers rcx, rdx, rdi.
measure:
    mov [r11 + START], eax
    mov edi, eax
    xor ecx, ecx
    add rax, rbx
1:  cmp byte ptr [rax + rcx], 10
    je  2f
    inc ecx
    cmp ecx, MAXN
    jbe 1b
    jmp too_big
2:  test ecx, ecx
    jz  bad_input
    lea edx, [rcx + 1]
    mov [r11 + STRIDE], edx
    mov [r11 + BACK + 8], edx        # south
    neg edx
    mov [r11 + BACK], edx            # north
    mov dword ptr [r11 + BACK + 4], 1
    mov dword ptr [r11 + BACK + 12], -1
    neg edx
    mov eax, ecx
    imul eax, edx
    add edi, eax                     # end
    sub eax, edx                     # last row
    shr ecx, 1                       # middle
    mov [r11 + CELLS], ecx
    add eax, ecx
    mov [r11 + CELLS + 8], eax
    mov eax, ecx
    imul eax, edx
    mov [r11 + CELLS + 12], eax
    lea eax, [rax + rdx - 2]
    mov [r11 + CELLS + 4], eax
    mov eax, edi
    ret

next_room:                           # flags: below if there is another
    mov eax, [roomsize]
    lea rbx, [rbx + rax]
1:  cmp rbx, r14
    jae 2f
    cmp byte ptr [rbx], 10
    jne 2f
    inc rbx
    jmp 1b
2:  cmp rbx, r14
    ret

# Flood grid r11 of room rbx from each door not reached yet. Fills floods and info,
# leaves rsi = grid. Clobbers rax, rcx, rdx, rdi, r8, r9, r12, r15, rbp.
connect:
    mov esi, [r11 + START]
    add rsi, rbx
    mov r12d, [r11 + STRIDE]
    lea r15d, [r10 + 1]              # first flood of this grid
    mov rbp, r12
    neg rbp
.irp door, 0, 1, 2, 3
    mov eax, [r11 + CELLS + \door * 4]
    xor r8d, r8d
    movzx ecx, byte ptr [rsi + rax]
    movzx ecx, byte ptr [r11 + DOORS + rcx]
    bt  ecx, \door
    jnc 1f                           # closed
    mov r8d, [info + rax * 8 + 4]
    cmp r8d, r15d
    jae 1f                           # reached already
    or  eax, \door << 12
    inc r10d
    call flood
    mov r8d, r10d
1:  mov [floods + \door * 4], r8d
.endr
    ret

# Visit everything reachable from entry eax, breadth first: with a queue, a cell does
# not have to wait for its predecessor. Seeing a cell twice means a cycle.
flood:
    push rbx
    mov ebx, offset queue
    mov [rbx], eax
    lea edi, [rbx + 4]
1:  mov r8d, [rbx]
    add ebx, 4
    mov eax, r8d
    and eax, 0xfff                   # cell
    cmp [info + rax * 8 + 4], r15d
    jae general
    mov [info + rax * 8], r8d
    mov [info + rax * 8 + 4], r10d
    lea r9, [rsi + rax]
    movzx edx, byte ptr [r9]
    movzx edx, byte ptr [r11 + DOORS + rdx]
    mov ecx, r8d
    shr ecx, 12
    and ecx, 3
    btr edx, ecx                     # not back out the way in
    and r8d, 0xffff0fff
    PUSH_IF 0, rbp
    PUSH_IF 1, 1
    PUSH_IF 2, r12
    PUSH_IF 3, -1
    cmp ebx, edi
    jb  1b
    pop rbx
    ret

# steps between cells eax and edx of a flooded tree -> rax. Clobbers rcx, rdx, r8, r9.
tree_distance:
    mov eax, [info + rax * 8]
    mov edx, [info + rdx * 8]
    mov r9d, edx
    shr r9d, 16                      # the flood usually started at the first one
    cmp eax, 0x10000
    jb  3f
    xor r9d, r9d
1:  cmp eax, edx
    je  3f
    jb  2f
    xchg eax, edx
2:  PARENT edx, r8d                  # the deeper one steps up
    inc r9d
    jmp 1b
3:  mov rax, r9
    ret

# Append the route between cells eax (door r8d) and edx (door r9d) to r13.
# Clobbers rax, rcx, rdx, rdi, r8, r9, r12.
route:
    mov eax, [info + rax * 8]
    mov edx, [info + rdx * 8]
1:  cmp eax, edx
    je  3f
    jb  2f
    xchg eax, edx
    xchg r8d, r9d
2:  mov ecx, edx
    and ecx, 0xfff
    movzx r12d, byte ptr [rsi + rcx]
    mov ecx, edx
    shr ecx, 12
    and ecx, 3
    lea edi, [r9 + rcx * 4]
    PARENT edx, r9d
    call 4f
    jmp 1b
3:  and eax, 0xfff
    movzx r12d, byte ptr [rsi + rax]
    lea edi, [r9 + r8 * 4]
4:  movzx edi, byte ptr [pair + rdi] # room r12, doors rdi
    movzx r12d, byte ptr [number + r12]
    lea edi, [rdi + r12 * 8]
    cmp r13, offset pieces + MAXPIECE * 2
    jae too_big
    mov [r13], di
    add r13, 2
    ret

# ---- any graph: relax door-to-door lengths until nothing changes ----
general:
    mov rsp, offset general_stack
    vpbroadcastq ymm7, [rip + infinite]
    mov edi, offset matrix0
1:  vmovdqa [rdi], ymm7
    add rdi, 32
    cmp rdi, offset matrixB + 256 * 128
    jb  1b
    vpxor xmm0, xmm0, xmm0
    mov edi, offset matrix0 + '.' * 128
    vmovdqa [rdi], ymm0
    vmovdqa [rdi + 32], ymm0
    vmovdqa [rdi + 64], ymm0
    vmovdqa [rdi + 96], ymm0
    mov r13d, offset matrix0         # lengths one level down
    mov r11d, offset layouts
    mov r10d, offset matrixA         # result
    mov dword ptr [levels_left], LEVELS + 1
general_level:
    lea rbx, [rip + buf]
general_room:
    movzx edi, byte ptr [rbx + 6]    # name; moved if the first pass got to it
    test edi, edi
    jnz 2f
    movzx edi, byte ptr [rbx + 9]
2:  shl edi, 7
    add rdi, r10
    call solve
    call next_room
    jb  general_room
    dec dword ptr [levels_left]
    jz  3f
    mov r11d, offset templates
    mov eax, offset matrixA
    mov ecx, offset matrixB
    mov r13d, r10d
    cmp r10d, eax
    mov r10d, eax
    cmove r10d, ecx
    jmp general_level
3:  mov rax, [r10 + 'T' * 128 + 3 * 32 + 8]
    mov rdx, INF
    cmp rax, rdx
    jae bad_input
    jmp print_u64

# 4x4 door-to-door lengths of grid r11 of room rbx -> rdi, from the lengths at r13
solve:
    mov esi, [r11 + START]
    add rsi, rbx
    mov r12d, [r11 + STRIDE]
    xor r8d, r8d                     # source door
solve_source:
    mov eax, offset dist
1:  vmovdqa [rax], ymm7
    add rax, 32
    cmp rax, offset dist + (MAXN + 3) * (MAXN + 1) * 32
    jb  1b
    # cell c is kept at dist + (c + MAXN + 1) * 32
    mov eax, [r11 + CELLS + r8 * 4]
    shl eax, 5
    lea ecx, [rax + r8 * 8]
    mov qword ptr [dist + (MAXN + 1) * 32 + rcx], 0
solve_sweep:
    xor r9d, r9d                     # changed?
    xor r15d, r15d                   # cell
    mov r14, r12
    imul r14, r12
    sub r14, r12                     # cells
solve_cell:
    movzx eax, byte ptr [rsi + r15]
    cmp al, 10
    je  solve_next
    shl eax, 7
    add rax, r13                     # its lengths
    mov rcx, r15
    shl rcx, 5
    add rcx, offset dist + (MAXN + 1) * 32
    # arrivals: through each door, or already there
    mov rdx, r12
    shl rdx, 5
    vmovdqa ymm0, [rcx]
    mov rbp, rcx
    sub rbp, rdx
    mov rbp, [rbp + 16]              # north neighbour's south door
    mov [rsp - 40], rbp
    mov rbp, [rcx + 32 + 24]
    mov [rsp - 32], rbp
    mov rbp, [rcx + rdx]
    mov [rsp - 24], rbp
    mov rbp, [rcx - 32 + 8]
    mov [rsp - 16], rbp
    vpcmpeqd ymm2, ymm2, ymm2
    vmovdqu ymm1, [rsp - 40]
    vpsubq ymm1, ymm1, ymm2          # one step
    vpcmpgtq ymm3, ymm0, ymm1
    vblendvpd ymm0, ymm0, ymm1, ymm3
    vmovapd ymm4, ymm0
.irp door, 0, 1, 2, 3                # and on to the other doors
    vpermq ymm1, ymm0, \door * 0x55
    vpaddq ymm1, ymm1, [rax + \door * 32]
    vpcmpgtq ymm3, ymm4, ymm1
    vblendvpd ymm4, ymm4, ymm1, ymm3
.endr
    vpcmpgtq ymm3, ymm7, ymm4        # keep infinity where it was
    vblendvpd ymm4, ymm7, ymm4, ymm3
    vpcmpeqq ymm3, ymm4, [rcx]
    vmovmskpd edx, ymm3
    xor edx, 15
    or  r9d, edx
    vmovapd [rcx], ymm4
solve_next:
    inc r15
    cmp r15, r14
    jb  solve_cell
    test r9d, r9d
    jnz solve_sweep
.irp door, 0, 1, 2, 3
    mov eax, [r11 + CELLS + \door * 4]
    shl eax, 5
    mov rax, [dist + (MAXN + 1) * 32 + rax + \door * 8]
    mov [rdi + \door * 8], rax
.endr
    add rdi, 32
    inc r8d
    cmp r8d, 4
    jb  solve_source
    mov r14d, offset buf             # end of input again
    add r14, [input_length]
    ret

.section .rodata
.balign 8
infinite: .quad INF
.bss
input_length: .skip 8
levels_left: .skip 8
.balign 64
        .skip 1024
general_stack:
