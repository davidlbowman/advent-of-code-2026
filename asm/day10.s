# Advent of Code 2026 - Day 10
.include "lib.inc"

.if PART == 1
# Part 1: product over regions of the summed
# robot-to-shelter distances.
# Per region, one breadth-first flood from all shelters at once, in the input buffer
# itself: visited cells turn into walls. Neighbours are queued without branching.
# Regions must be enclosed by walls.

.bss
.balign 64
queue:  .skip BUFSZ * 8              # position, distance (dwords)

BEGIN
    mov r14d, 1                      # product
    xor r12d, r12d                   # region start
    vpbroadcastb ymm2, [rip + shelter]
region:
    cmp r12, rbp
    jae done
    cmp byte ptr [rsi + r12], 10
    jne 1f
    inc r12
    jmp region
1:  mov r13, r12                     # line length
2:  inc r13
    cmp r13, rbp
    jae 3f
    cmp byte ptr [rsi + r13], 10
    jne 2b
3:  sub r13, r12
    inc r13                          # r13 = stride
    mov r15, r12
4:  add r15, r13                     # r15 = region end
    cmp r15, rbp
    jae 5f
    cmp byte ptr [rsi + r15], 10
    jne 4b
5:  cmp r15, rbp
    cmova r15, rbp

    lea r8, [rip + queue]            # r8 = head, r9 = tail
    mov r9, r8
6:  vpcmpeqb ymm0, ymm2, [rsi + r12] # shelters
    vpmovmskb eax, ymm0
    mov rdx, r15
    sub rdx, r12
    cmp rdx, 32
    jae 7f
    bzhi eax, eax, edx
7:  test eax, eax
    jz  8f
    tzcnt edx, eax
    blsr eax, eax
    add edx, r12d
    mov [r9], rdx
    mov byte ptr [rsi + rdx], '#'
    add r9, 8
    jmp 7b
8:  add r12, 32
    cmp r12, r15
    jb  6b

    xor ebx, ebx                     # sum of distances
    mov rdx, r13
    neg rdx
    jmp 10f
.balign 32
9:  mov r10, [r8]
    add r8, 8
    mov ecx, r10d
    add rcx, rsi
    mov rax, 1 << 32
    add r10, rax                     # neighbours are one step further
    mov r11, r10
    shr r11, 32
.irp d, 1, -1, r13, rdx
    movzx eax, byte ptr [rcx + \d]
    mov byte ptr [rcx + \d], '#'
    xor edi, edi
    cmp eax, '@'
    cmove edi, r11d                  # a robot: add its distance
    add ebx, edi
    lea rdi, [r10 + \d]              # position and distance
    mov [r9], rdi
    xor edi, edi
    cmp eax, '#'
    setne dil                        # queued only if it was open
    lea r9, [r9 + rdi * 8]
.endr
10: cmp r8, r9
    jb  9b
    imul r14, rbx
    mov r12, r15
    jmp region
done:
    mov rax, r14
    jmp print_u64

.section .rodata
shelter: .ascii "S"

.else
# Part 2: product over regions of the fewest broadcast
# moves that put every robot on its shelter at once.
#
# Every robot has its own walled-in pocket. A* over the tuple of positions, always with
# a bound that drops by at most one per move, so the first time a tuple is taken from
# the queue is final, and an estimate grows by 0, 1 or 2 per move: a ring of four
# queues is a complete priority queue.
#   2 robots:  bound = the larger distance to the shelter. A state is a pair of cell
#              numbers; one bit per pair marks the finished ones; all four moves are
#              worked out side by side.
#   3 or more: bound = the exact answer for the worst pair of robots, from tables
#              filled by bit-parallel floods backwards from the shelters.
# Regions must be enclosed by walls.

.equ MAXR,   32                      # robots per region
.equ MAXC,   32000                   # cells per pocket
.equ PAIRS,  1 << 25                 # 2 robots: states
.equ ARENA,  1 << 27                 # 3+ robots: bytes of pair tables
.equ QUEUE,  1 << 26                 # bytes per queue
.equ MAXHASH, 22
.equ MAXCOL, 1 << 14                 # 3+ robots: cells in all their boxes
.equ SETSIZE, 1 << 21                # 3+ robots: bytes per set of pairs

.bss
.balign 64
tails:   .skip 32                    # one per queue
tmp:     .skip 32
count:   .skip 8                     # robots
nbase:   .skip (MAXR + 1) * 4        # cell c of robot i has index nbase[i] + c (c from 1)
start:   .skip MAXR * 4              # cell each robot starts on (shelters are cell 1)
box:     .skip MAXR * 16             # first row, first column, height
rowof:   .skip MAXR * 4              # state being rated: its table rows and columns
colof:   .skip MAXR * 4
hashbits: .skip 8
bitmap_used: .skip 8
product: .skip 8
.balign 4096
ids:     .skip BUFSZ * 2             # per input byte: cell number, 0 = none
.balign 64
cells:   .skip BUFSZ * 4             # per cell index: position
.balign 64
moves:    .skip BUFSZ * 16            # cells after a move right, left, down, up; then
                                     # the distances to the shelter from those (words)
.balign 64
dists:   .skip BUFSZ * 2             # distance to the shelter
.balign 64
moved:   .skip 1 << 20               # 3+ robots: 4 qwords, the cells shifted into place
placed:  .skip 1 << 18               # 3+ robots: table row address, column (dwords)
.balign 64
open:    .skip 4 * MAXCOL / 8        # per move: cells it leads out of, as bits
shut:    .skip 4 * MAXCOL / 8        # ... and cells where it runs into a wall
wanted:  .skip MAXCOL / 8            # the cells the robots start on
flips:   .skip 8 * 32
last_step: .skip 64
.balign 4096
reached: .skip SETSIZE               # sets of pairs; row c is robot i on cell c
newest:  .skip SETSIZE
coming:  .skip SETSIZE
planes:  .skip 8 * SETSIZE
.balign 4096
done_bits: .skip PAIRS / 8
hashkeys: .skip 8 << MAXHASH
hashcost: .skip 2 << MAXHASH
.balign 4096
        .skip 1 << 16
arena:   .skip ARENA
        .skip 1 << 16
queues:  .skip QUEUE * 4

.section .rodata
.balign 32
pack:    .set m, 0                   # move the dwords picked by a 4-bit mask to the front
         .rept 16
         .set n, 0
         .irp d, 0, 1, 2, 3
         .if m >> \d & 1
         .byte 4 * \d, 4 * \d + 1, 4 * \d + 2, 4 * \d + 3
         .set n, n + 4
         .endif
         .endr
         .fill 16 - n, 1, 0x80
         .set m, m + 1
         .endr
ones16:  .fill 8, 2, 1
low5:    .fill 4, 4, 31
.balign 32
spread:  .fill 8, 1, 0
         .fill 8, 1, 1
         .fill 8, 1, 2
         .fill 8, 1, 3
select:  .rept 4
         .quad 0x8040201008040201
         .endr

BEGIN
    mov qword ptr [product], 1
    xor r12d, r12d                   # r12 = region start
region:
    cmp r12, rbp
    jae all_done
    cmp byte ptr [buf + r12], 10
    jne 1f
    inc r12
    jmp region
all_done:
    mov rax, [product]
    jmp print_u64

1:  mov r13, r12
2:  inc r13
    cmp r13, rbp
    jae 3f
    cmp byte ptr [buf + r13], 10
    jne 2b
3:  sub r13, r12
    inc r13                          # r13 = stride
    mov r15, r12
4:  add r15, r13                     # r15 = region end
    cmp r15, rbp
    jae 5f
    cmp byte ptr [buf + r15], 10
    jne 4b
5:  cmp r15, rbp
    cmova r15, rbp

    # ---- number the cells of every pocket outwards from its shelter ----
    mov qword ptr [count], 0
    mov dword ptr [nbase], 0
    mov r14, r12
find_shelter:
    vpbroadcastb ymm0, [rip + shelter]
6:  cmp r14, r15
    jae pockets_done
    vpcmpeqb ymm1, ymm0, [buf + r14]
    vpmovmskb eax, ymm1
    test eax, eax
    jnz 7f
    add r14, 32
    jmp 6b
7:  tzcnt eax, eax
    add r14, rax
    cmp r14, r15
    jae pockets_done
    call pocket
    inc r14
    jmp find_shelter
pockets_done:
    push r12
    push r13
    push r15
    push rbp
    mov eax, [count]
    cmp eax, 2
    jb  few
    je  two_robots
    call many
    jmp region_done
few:                                 # no robot: no moves. One: its distance
    test eax, eax
    jz  region_done
    mov eax, [start]
    movzx eax, word ptr [dists + rax * 2]
region_done:                         # rax = fewest moves
    imul rax, [product]
    mov [product], rax
    pop rbp
    pop r15
    pop r13
    pop r12
    mov r12, r15
    jmp region

# Flood the pocket around the shelter at r14. Clobbers all but r12-r15, rbp.
pocket:
    mov eax, [count]
    cmp eax, MAXR
    jae too_big
    mov ebx, [nbase + rax * 4]       # rbx = index of cell 0
    mov dword ptr [cells + rbx * 4 + 4], r14d
    mov word ptr [dists + rbx * 2 + 2], 0
    mov word ptr [ids + r14 * 2], 1
    mov r8d, 1                       # cells
    mov r9d, 1                       # next to expand
    xor r11d, r11d                   # the robot's cell
    push r14
    mov r14, r13
    neg r14
8:  lea rcx, [rbx + r9]
    mov r10d, [cells + rcx * 4]
    movzx edi, word ptr [dists + rcx * 2]
    inc edi
.irp d, 1, -1, r13, r14
    lea rsi, [r10 + \d]
    movzx eax, byte ptr [buf + rsi]
    movzx edx, word ptr [ids + rsi * 2]
    lea rcx, [rbx + r8 + 1]          # number it if it is open and new
    mov [cells + rcx * 4], esi
    mov [dists + rcx * 2], di
    xor ecx, ecx
    neg edx
    sbb edx, edx                     # -1 if it has a number
    cmp eax, '#'
    setne cl
    andn ecx, edx, ecx
    add r8d, ecx
    neg ecx
    and ecx, r8d
    or  [ids + rsi * 2], cx
    cmp eax, '@'
    movzx edx, word ptr [ids + rsi * 2]
    cmove r11d, edx
.endr
    inc r9d
    cmp r9d, r8d
    jbe 8b
    cmp r8d, MAXC
    ja  too_big
    test r11d, r11d
    jz  9f                           # nobody here
    mov eax, [count]
    mov [start + rax * 4], r11d
    inc eax
    mov [count], eax
    add ebx, r8d
    mov [nbase + rax * 4], ebx
    # where every move leads, and how far that is from the shelter
    lea r11d, [rbx + 1]
    sub ebx, r8d                     # cell 0 again
    lea r9d, [rbx + 1]
10: mov r10d, [cells + r9 * 4]
    mov edi, r9d
    shl edi, 4
    mov r8d, r9d
    sub r8d, ebx                     # own number: a wall means staying
    .set k, 0
.irp d, 1, -1, r13, r14
    lea rsi, [r10 + \d]
    movzx eax, word ptr [ids + rsi * 2]
    test eax, eax
    cmovz eax, r8d
    mov [moves + rdi + k], ax
    add eax, ebx
    movzx eax, word ptr [dists + rax * 2]
    mov [moves + rdi + 8 + k], ax
    .set k, k + 2
.endr
    inc r9d
    cmp r9d, r11d
    jb  10b
9:  pop r14
    ret

.macro RESET_QUEUES
    mov eax, offset queues
    mov [tails], rax
    add rax, QUEUE
    mov [tails + 8], rax
    add rax, QUEUE
    mov [tails + 16], rax
    add rax, QUEUE
    mov [tails + 24], rax
.endm

# queue r13 of bound r8 is used up: empty it and go to the next bound's, or give up
# after three empty ones. r9 = its start.
.macro NEXT_BOUND loop
    mov r9, r13
    shl r9, 26                       # * QUEUE
    add r9, offset queues
    mov [tails + r13 * 8], r9
    inc r8d
    mov r13d, r8d
    and r13d, 3
    mov r9, r13
    shl r9, 26
    add r9, offset queues
    xor eax, eax
    cmp r9, [tails + r13 * 8]
    lea eax, [r14 + 1]
    mov r14d, 0
    cmove r14d, eax
    cmp r14d, 3
    ja  bad_input                    # it cannot be done
    jmp \loop
.endm

# ---------------------------------------------------------------------
# state = cell of robot 1 | cell of robot 0 << 16
two_robots:
    mov eax, [nbase + 4]
    mov r10d, eax                    # r10 = index of cell 0 of robot 1
    mov r11d, [nbase + 8]
    sub r11d, eax
    inc r11d                         # r11 = cell numbers of robot 1: bits per row
    inc eax
    imul rax, r11
    cmp rax, PAIRS
    ja  too_big
    lea rcx, [rax + 7]
    shr rcx, 3
    xchg rcx, [bitmap_used]          # clear what an earlier region used
    mov edi, offset done_bits
    xor eax, eax
    rep stosb
    mov eax, r11d
    shl eax, 16
    or  eax, 1
    vmovd xmm12, eax
    vpshufd xmm12, xmm12, 0          # (1, row length) pairs of words
    vmovdqa xmm13, [low5]
    vmovdqa xmm14, [ones16]
    vpcmpeqd xmm15, xmm15, xmm15
    mov ebp, r10d
    shl rbp, 4
    add rbp, offset moves            # rbp = moves of robot 1
    mov eax, [start]
    mov ecx, [start + 4]
    movzx r8d, word ptr [dists + rax * 2]
    lea edx, [r10 + rcx]
    movzx edx, word ptr [dists + rdx * 2]
    cmp r8d, edx
    cmovb r8d, edx                   # r8 = current bound
    shl eax, 16
    or  eax, ecx
    mov r9d, offset queues           # r9 = head of this bound's queue
    lea r12, [r9 + 4]                # r12, r13, r14 = tails for this bound, +1, +2
    mov [r9], eax
    lea r13, [r9 + QUEUE]
    lea r14, [r13 + QUEUE]
    mov [tails + 8], r13
    mov [tails + 16], r14
    lea eax, [r10 + r10]
    add rax, offset dists
    mov r15, rax                     # r15 = distances of robot 1
    # Nothing in here is hard to predict: a state met again just queues no moves.
.balign 32
pair_state:
    cmp r9, r12
    jae pair_bound
    mov eax, [r9]
    add r9, 4
    movzx ecx, ax                    # robot 1
    shr eax, 16                      # robot 0
    mov edx, eax
    imul edx, r11d
    add edx, ecx
    mov ebx, edx
    shr ebx, 5
    mov edi, [done_bits + rbx * 4]
    bts edi, edx
    mov [done_bits + rbx * 4], edi
    sbb ebx, ebx                     # -1 if it was finished before
    movzx esi, word ptr [dists + rax * 2]
    movzx edi, word ptr [r15 + rcx * 2]
    cmp esi, edi
    cmovb esi, edi                   # its distance bound
    test esi, esi
    jz  pair_solved
    dec esi
    shl eax, 4
    shl ecx, 4
    vmovdqa xmm0, [moves + rax]
    vmovdqa xmm1, [rbp + rcx]
    vpunpcklwd xmm2, xmm1, xmm0      # four next states
    vpmaddwd xmm4, xmm2, xmm12       # their bit numbers
    vpmaxuw xmm3, xmm0, xmm1         # their bounds, in the upper half
    vpunpckhwd xmm3, xmm3, xmm3
    vpsrld xmm3, xmm3, 16
    vmovd xmm0, esi
    vpbroadcastd xmm0, xmm0
    vpsubd xmm3, xmm3, xmm0          # growth of the estimate: 0, 1 or 2
    vpsrld xmm5, xmm4, 5
    vmovd eax, xmm5
    vpextrd ecx, xmm5, 1
    vmovd xmm7, [done_bits + rax * 4]
    vpinsrd xmm7, xmm7, [done_bits + rcx * 4], 1
    vpextrd eax, xmm5, 2
    vpextrd ecx, xmm5, 3
    vpinsrd xmm7, xmm7, [done_bits + rax * 4], 2
    vpinsrd xmm7, xmm7, [done_bits + rcx * 4], 3
    vpand xmm4, xmm4, xmm13
    vpsrlvd xmm7, xmm7, xmm4
    vpslld xmm7, xmm7, 31
    vpsrad xmm7, xmm7, 31            # all ones: finished
    vmovd xmm1, ebx
    vpbroadcastd xmm1, xmm1
    vpor xmm7, xmm7, xmm1
    vpor xmm3, xmm3, xmm7            # -1: do not queue
    # one queue per growth: pack the states that go there
    vpxor xmm0, xmm0, xmm0
    vpcmpeqd xmm0, xmm0, xmm3
    vmovmskps eax, xmm0
    vpsrld xmm1, xmm15, 31           # 1
    vpcmpeqd xmm0, xmm1, xmm3
    vmovmskps ecx, xmm0
    vpaddd xmm1, xmm1, xmm1          # 2
    vpcmpeqd xmm0, xmm1, xmm3
    vmovmskps edx, xmm0
.irp pair, 0, 1, 2
  .if \pair == 0
    popcnt ebx, eax
    shl eax, 4
    vpshufb xmm0, xmm2, [pack + rax]
    vmovdqu [r12], xmm0
    lea r12, [r12 + rbx * 4]
  .elseif \pair == 1
    popcnt ebx, ecx
    shl ecx, 4
    vpshufb xmm0, xmm2, [pack + rcx]
    vmovdqu [r13], xmm0
    lea r13, [r13 + rbx * 4]
  .else
    popcnt ebx, edx
    shl edx, 4
    vpshufb xmm0, xmm2, [pack + rdx]
    vmovdqu [r14], xmm0
    lea r14, [r14 + rbx * 4]
  .endif
.endr
    jmp pair_state
pair_bound:                          # rotate the three queues
    mov rax, [tails]                 # (starts of the queues in use)
    test rax, rax
    jnz 1f
    mov eax, offset queues
1:  mov rcx, [tails + 8]
    mov rdx, [tails + 16]
    mov [tails], rcx
    mov [tails + 8], rdx
    mov [tails + 16], rax
    inc r8d
    mov r9, rcx
    mov r12, r13
    mov r13, r14
    mov r14, rax
    cmp r9, r12
    jb  pair_state
    cmp rdx, r13
    jb  pair_state
    jmp bad_input                    # nothing left: it cannot be done
pair_solved:
    mov eax, r8d
    jmp region_done

# ---------------------------------------------------------------------
# state = 64 bits, an equal number of bits per robot
many:
    # ---- r14 = bits per robot ----
    xor eax, eax
    xor ecx, ecx
1:  mov edx, [nbase + rcx * 4 + 4]
    sub edx, [nbase + rcx * 4]
    cmp eax, edx
    cmovb eax, edx
    inc ecx
    cmp ecx, [count]
    jb  1b
    bsr r14d, eax
    inc r14d
    imul ecx, r14d
    cmp ecx, 64
    ja  too_big
    mov ecx, [count]
    cmp dword ptr [nbase + rcx * 4], (1 << 15) - 1
    ja  too_big

    # ---- lay every pocket out in a box, rows of a common width ----
    xor r15d, r15d                   # robot
    xor ebx, ebx                     # width - 1
    xor esi, esi                     # cell index
box_robot:
    mov edi, [nbase + r15 * 4 + 4]
    mov r8d, -1                      # smallest row, column
    mov r9d, -1
    xor r10d, r10d                   # largest row
    xor r11d, r11d                   # largest column
2:  inc esi
    mov eax, [cells + rsi * 4]
    sub eax, r12d
    xor edx, edx
    div r13d
    mov [placed + rsi * 8], edx
    mov [placed + rsi * 8 + 4], eax
    cmp eax, r8d
    cmovb r8d, eax
    cmp eax, r10d
    cmova r10d, eax
    cmp edx, r9d
    cmovb r9d, edx
    cmp edx, r11d
    cmova r11d, edx
    cmp esi, edi
    jb  2b
    sub r11d, r9d
    cmp ebx, r11d
    cmovb ebx, r11d
    sub r10d, r8d
    inc r10d
    mov eax, r15d
    shl eax, 4
    mov [box + rax], r8d
    mov [box + rax + 4], r9d
    mov [box + rax + 8], r10d
    inc r15d
    cmp r15d, [count]
    jb  box_robot
    inc ebx                          # rbx = width
    cmp ebx, 63
    ja  too_big

    # ---- cells of robots 1, 2, ... as one row of bits: columns, and which are free ----
    vpxor xmm0, xmm0, xmm0
    mov edi, offset open
    mov ecx, 8 * MAXCOL / 8 / 32
3:  vmovdqa [rdi], ymm0
    add edi, 32
    dec ecx
    jnz 3b
    xor r15d, r15d
    xor ebp, ebp                     # first column of this robot
    xor esi, esi
place_robot:
    mov ecx, r15d
    shl ecx, 4
    mov r8d, [box + rcx]
    mov r9d, [box + rcx + 4]
    mov r11d, [nbase + r15 * 4]
4:  inc esi
    mov eax, [placed + rsi * 8 + 4]
    sub eax, r8d
    imul eax, ebx
    add eax, [placed + rsi * 8]
    sub eax, r9d
    add eax, ebp
    mov [placed + rsi * 8 + 4], eax  # column
    test r15d, r15d
    jz  6f                           # robot 0 is never the second of a pair
    cmp eax, MAXCOL - 256
    jae too_big
    mov edx, esi
    sub edx, r11d
    mov edi, esi
    shl edi, 4
.irp k, 0, 1, 2, 3
    movzx r10d, word ptr [moves + rdi + 2 * \k]
    cmp r10d, edx
    mov r10d, offset open + \k * MAXCOL / 8
    mov ecx, offset shut + \k * MAXCOL / 8
    cmove r10d, ecx
    bts dword ptr [r10], eax
.endr
6:  cmp esi, [nbase + r15 * 4 + 4]
    jb  4b
    test r15d, r15d
    jz  7f
    mov ecx, r15d
    shl ecx, 4
    mov eax, [box + rcx + 8]
    imul eax, ebx
    add ebp, eax
7:  inc r15d
    cmp r15d, [count]
    jb  place_robot
    lea r11d, [rbp + 255]
    shr r11d, 8
    shl r11d, 5                      # r11 = bytes per row of bits

    # ---- table rows, and every cell's moves shifted to its place in the state ----
    mov edi, offset arena
    xor r15d, r15d
    xor ecx, ecx                     # shift
row_robot:
    mov esi, [nbase + r15 * 4]
    vmovd xmm1, ecx
5:  inc esi
    mov [placed + rsi * 8], edi
    lea rdi, [rdi + r11 * 8]
    mov eax, esi
    shl eax, 4
    vpmovzxwq ymm0, [moves + rax]
    vpsllq ymm0, ymm0, xmm1
    shl eax, 1
    vmovdqa [moved + rax], ymm0
    cmp esi, [nbase + r15 * 4 + 4]
    jb  5b
    cmp rdi, offset arena + ARENA
    ja  too_big
    add ecx, r14d
    inc r15d
    cmp r15d, [count]
    jb  row_robot
    cmp r11d, MAXCOL / 8
    ja  too_big

    # ---- number of moves for every pair of robots i < j ----
    # Backwards from both on their shelters, one move at a time. A set of pairs is, for
    # each cell of robot i, a row of bits: the cells of all other robots j. The number of
    # moves is kept as bit planes too, in Gray code, so each step touches one plane.
    # Stops a little after the pairs we start from are reached; what is further away
    # counts as that far, which is still a valid bound.
    push r14
    push r11
    vmovd xmm12, ebx                 # shifts by one box row
    mov eax, 64
    sub eax, ebx
    vmovd xmm13, eax
    xor r15d, r15d                   # i
table_i:
    mov r14d, [nbase + r15 * 4 + 4]
    sub r14d, [nbase + r15 * 4]      # r14 = cells of robot i
    lea r12d, [r11 + 32]             # r12 = distance between rows in a set
    lea eax, [r14 + 2]
    imul eax, r12d
    cmp eax, SETSIZE
    ja  too_big
    lea ecx, [rax + 7]
    shr ecx, 3
    mov edx, ecx
    xor eax, eax
    mov edi, offset reached
    rep stosq
    mov ecx, edx
    mov edi, offset newest
    rep stosq
    mov ecx, edx
    mov edi, offset coming
    rep stosq
.irp k, 0, 1, 2, 3, 4, 5, 6, 7
    mov ecx, edx
    mov edi, offset planes + \k * SETSIZE
    rep stosq
.endr
    vpxor xmm0, xmm0, xmm0
    mov edi, offset wanted
    mov ecx, MAXCOL / 256
8:  vmovdqa [rdi], ymm0
    add edi, 32
    dec ecx
    jnz 8b
    lea ecx, [r15 + 1]
9:  mov eax, [nbase + rcx * 4]
    mov edx, [placed + rax * 8 + 12] # shelter of j
    lea edi, [r12 + 32]              # row of cell 1
    bts dword ptr [reached + rdi], edx
    bts dword ptr [newest + rdi], edx
    add eax, [start + rcx * 4]
    mov edx, [placed + rax * 8 + 4]
    bts dword ptr [wanted], edx
    inc ecx
    cmp ecx, [count]
    jb  9b

    mov r13d, 1                      # step
    mov r9d, offset newest + 32
    mov r10d, offset coming + 32
    mov dword ptr [last_step], 254
flood_step:
    push r10
    tzcnt eax, r13d
    imul eax, eax, SETSIZE
    lea r8d, [rax + planes + 32]     # the plane that changes now
    add r8d, r12d
    add r10d, r12d
    mov ebx, offset reached + 32
    add ebx, r12d
    mov esi, [nbase + r15 * 4]
    inc esi
    shl esi, 4
    add esi, offset moves            # moves of cell 1
    mov edi, r14d
    vpxor xmm15, xmm15, xmm15        # anything new?
flood_row:
    movzx eax, word ptr [rsi]
    movzx ecx, word ptr [rsi + 2]
    movzx edx, word ptr [rsi + 4]
    movzx ebp, word ptr [rsi + 6]
    imul eax, r12d
    imul ecx, r12d
    imul edx, r12d
    imul ebp, r12d
    add rax, r9
    add rcx, r9
    add rdx, r9
    add rbp, r9
    push rsi
    xor esi, esi
flood_chunk:
    vmovdqa ymm0, [rax + rsi]
    vmovdqu ymm1, [rax + rsi + 8]
    vpsrlq ymm2, ymm0, 1
    vpsllq ymm1, ymm1, 63
    vpor ymm2, ymm2, ymm1
    vpand ymm2, ymm2, [open + rsi]
    vpand ymm0, ymm0, [shut + rsi]
    vpor ymm8, ymm0, ymm2
    vmovdqa ymm0, [rcx + rsi]
    vmovdqu ymm1, [rcx + rsi - 8]
    vpaddq ymm2, ymm0, ymm0
    vpsrlq ymm1, ymm1, 63
    vpor ymm2, ymm2, ymm1
    vpand ymm2, ymm2, [open + MAXCOL / 8 + rsi]
    vpand ymm0, ymm0, [shut + MAXCOL / 8 + rsi]
    vpor ymm8, ymm8, ymm0
    vpor ymm8, ymm8, ymm2
    vmovdqa ymm0, [rdx + rsi]
    vmovdqu ymm1, [rdx + rsi + 8]
    vpsrlq ymm2, ymm0, xmm12
    vpsllq ymm1, ymm1, xmm13
    vpor ymm2, ymm2, ymm1
    vpand ymm2, ymm2, [open + 2 * MAXCOL / 8 + rsi]
    vpand ymm0, ymm0, [shut + 2 * MAXCOL / 8 + rsi]
    vpor ymm8, ymm8, ymm0
    vpor ymm8, ymm8, ymm2
    vmovdqa ymm0, [rbp + rsi]
    vmovdqu ymm1, [rbp + rsi - 8]
    vpsllq ymm2, ymm0, xmm12
    vpsrlq ymm1, ymm1, xmm13
    vpor ymm2, ymm2, ymm1
    vpand ymm2, ymm2, [open + 3 * MAXCOL / 8 + rsi]
    vpand ymm0, ymm0, [shut + 3 * MAXCOL / 8 + rsi]
    vpor ymm8, ymm8, ymm0
    vpor ymm8, ymm8, ymm2
    vmovdqa ymm3, [rbx + rsi]        # reached before
    vpandn ymm8, ymm3, ymm8
    vpxor ymm4, ymm3, [r8 + rsi]
    vmovdqa [r8 + rsi], ymm4
    vpor ymm3, ymm3, ymm8
    vmovdqa [rbx + rsi], ymm3
    vmovdqa [r10 + rsi], ymm8
    vpor ymm15, ymm15, ymm8
    add esi, 32
    cmp esi, r11d
    jb  flood_chunk
    pop rsi
    add rsi, 16
    add r8, r12
    add rbx, r12
    add r10, r12
    dec edi
    jnz flood_row
    pop r10
    xchg r9, r10
    cmp r13d, [last_step]
    jae flood_over
    vptest ymm15, ymm15
    jz  flood_over
    inc r13d
    cmp dword ptr [last_step], 254
    jne flood_step
    mov eax, [start + r15 * 4]       # are all the pairs we start from in?
    imul eax, r12d
    xor ecx, ecx
    vpxor xmm0, xmm0, xmm0
10: vmovdqa ymm1, [reached + 32 + rax + rcx]
    vpandn ymm1, ymm1, [wanted + rcx]
    vpor ymm0, ymm0, ymm1
    add ecx, 32
    cmp ecx, r11d
    jb  10b
    vptest ymm0, ymm0
    jnz flood_step
    mov eax, r13d                    # an eighth further
    shr eax, 3
    add eax, r13d
    cmp eax, 254
    mov ecx, 253
    cmovae eax, ecx
    mov [last_step], eax
    jmp flood_step
flood_over:                          # r13 = last step: planes to bytes
    mov eax, r13d
    shr eax, 1
    xor eax, r13d
    vmovd xmm0, eax
    vpbroadcastb ymm0, xmm0          # its Gray code
    mov ecx, 8
    mov edi, offset flips
11:
    vpxor xmm2, xmm2, xmm2
    vpcmpgtb ymm1, ymm2, ymm0
    vmovdqa [rdi], ymm1              # top bit first
    vpaddb ymm0, ymm0, ymm0
    add edi, 32
    dec ecx
    jnz 11b
    vmovdqa ymm8, [spread]
    vmovdqa ymm9, [select]
    mov esi, [nbase + r15 * 4]
    mov ebx, r14d
    mov eax, r12d
12: inc esi
    mov edi, [placed + rsi * 8]
    xor ecx, ecx
13: vpxor xmm2, xmm2, xmm2           # running xor
    vpxor xmm3, xmm3, xmm3           # number
.irp k, 7, 6, 5, 4, 3, 2, 1, 0
    vpbroadcastd ymm0, [planes + \k * SETSIZE + 32 + rax + rcx]
    vpshufb ymm0, ymm0, ymm8
    vpand ymm0, ymm0, ymm9
    vpcmpeqb ymm0, ymm0, ymm9
    vpxor ymm0, ymm0, [flips + (7 - \k) * 32]
    vpxor ymm2, ymm2, ymm0
    vpaddb ymm3, ymm3, ymm3
    vpsubb ymm3, ymm3, ymm2
.endr
    vmovdqu [rdi + rcx * 8], ymm3
    add ecx, 4
    cmp ecx, r11d
    jb  13b
    add eax, r12d
    dec ebx
    jnz 12b
    inc r15d
    lea eax, [r15 + 1]
    cmp eax, [count]
    jb  table_i
    pop r11
    pop r14

    # ---- A* ----
    mov ecx, 13
    mov [hashbits], ecx
search:
    mov ecx, [hashbits]              # hash tables: state 0 cannot occur
    mov eax, 1
    shl eax, cl
    mov ecx, eax
    push rcx
    mov edi, offset hashkeys
    xor eax, eax
    rep stosq
    pop rcx
    lea r15d, [rcx + rcx * 2]
    shr r15d, 2                      # r15 = states allowed before it grows
    RESET_QUEUES
    # r12 = start, goal on the stack
    xor r12d, r12d
    xor ebp, ebp
    mov ebx, [count]
9:  dec ebx
    shlx r12, r12, r14
    shlx rbp, rbp, r14
    mov eax, [start + rbx * 4]
    or  r12, rax
    or  rbp, 1                       # all on cell 1
    test ebx, ebx
    jnz 9b
    mov rax, r12
    call rate
    mov r8d, eax                     # r8 = current bound
    mov r13d, eax
    and r13d, 3
    mov r9, r13
    shl r9, 26
    add r9, offset queues
    mov [r9], r12
    mov qword ptr [r9 + 8], 0
    add qword ptr [tails + r13 * 8], 16
    mov rax, r12
    call lookup
    mov [hashkeys + rdi * 8], r12
    mov word ptr [hashcost + rdi * 2], 0
    push r14
    mov r12d, r14d                   # r12 = bits per robot from here on
    xor r14d, r14d
state:
    cmp r9, [tails + r13 * 8]
    je  bound
    mov rax, [r9]
    mov r11d, [r9 + 8]               # moves so far
    add r9, 16
    call lookup
    cmp word ptr [hashcost + rdi * 2], r11w
    jb  state                        # reached more cheaply since
    cmp rax, rbp
    je  solved
    # all four next states: sum of each robot's contribution
    vpxor xmm0, xmm0, xmm0
    xor ebx, ebx
11: bzhi rcx, rax, r12
    shrx rax, rax, r12
    add ecx, [nbase + rbx * 4]
    shl ecx, 5
    vpaddq ymm0, ymm0, [moved + rcx]
    inc ebx
    cmp ebx, [count]
    jb  11b
    vmovdqa [tmp], ymm0
    inc r11d
    xor r10d, r10d
12: mov rax, [tmp + r10 * 8]
    call lookup
    cmp qword ptr [hashkeys + rdi * 8], 0
    je  13f
    cmp word ptr [hashcost + rdi * 2], r11w
    jbe 14f
    jmp 15f
13: dec r15d
    jz  grow
15: mov [hashkeys + rdi * 8], rax
    mov [hashcost + rdi * 2], r11w
    push rax
    xchg r12, r14
    call rate
    xchg r12, r14
    pop rcx
    cmp eax, 255
    je  14f                          # some pair can never finish from there
    add eax, r11d
    and eax, 3
    mov rdi, [tails + rax * 8]
    mov [rdi], rcx
    mov [rdi + 8], r11
    add rdi, 16
    mov [tails + rax * 8], rdi
14: inc r10d
    cmp r10d, 4
    jb  12b
    jmp state
bound:
    NEXT_BOUND state
grow:
    pop r14
    mov ecx, [hashbits]
    add ecx, 2
    cmp ecx, MAXHASH
    ja  too_big
    mov [hashbits], ecx
    jmp search
solved:
    pop r14
    mov eax, r11d
    ret

# rax = state -> rdi = its hash slot, or the free one where it belongs.
# Clobbers rcx.
lookup:
    mov rdi, 0x9E3779B97F4A7C15
    imul rdi, rax
    mov ecx, 64
    sub ecx, [hashbits]
    shrx rdi, rdi, rcx
1:  mov rcx, [hashkeys + rdi * 8]
    test rcx, rcx
    jz  2f
    cmp rcx, rax
    je  2f
    inc edi
    mov ecx, [hashbits]
    bzhi edi, edi, ecx
    jmp 1b
2:  ret

# rax = state, r14 = bits per robot -> eax = worst pair's moves.
# Clobbers rcx, rdx, rsi, rdi, rbx.
rate:
    push r14
    xor ebx, ebx
1:  bzhi rcx, rax, r14
    shrx rax, rax, r14
    add ecx, [nbase + rbx * 4]
    mov rdx, [placed + rcx * 8]
    mov [rowof + rbx * 4], edx
    shr rdx, 32
    mov [colof + rbx * 4], edx
    inc ebx
    cmp ebx, [count]
    jb  1b
    xor eax, eax                     # largest so far, three ways
    xor ecx, ecx
    xor r14d, r14d
.macro WORSE max, row
    mov edi, [rowof + (\row) * 4]
    movzx edi, byte ptr [rdi + rdx]
    cmp \max, edi
    cmovb \max, edi
.endm
    .set j, 1                        # every pair written out: no loops to mispredict
.rept MAXR - 1
    mov edx, [colof + j * 4]
    .set i, 0
  .rept j
    .if i % 3 == 0
    WORSE eax, i
    .elseif i % 3 == 1
    WORSE ecx, i
    .else
    WORSE r14d, i
    .endif
    .set i, i + 1
  .endr
    .set j, j + 1
    cmp ebx, j
    je  rated
.endr
rated:
    cmp eax, ecx
    cmovb eax, ecx
    cmp eax, r14d
    cmovb eax, r14d
    pop r14
    ret

.section .rodata
shelter: .ascii "S"

.endif
