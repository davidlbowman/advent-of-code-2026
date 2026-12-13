# Advent of Code 2026 - Day 12, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Every room's doors sit at the centre of each wall, so a recursively deployed
# room behaves like a "super room" whose own centre doors are its only useful
# entrances. Level 0: BFS inside each mundane room gives a 4x4 door-to-door
# distance matrix. Level k: Dijkstra over the recursive template, using the
# level k-1 matrices of its cells, gives the level-k matrix. Room T after
# eight expansions plus the mundane deployment is level 9; the answer is its
# west-door to east-door distance.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ,   1 << 20            # max input size
.equ MAXN,    32                 # max room side
.equ LEVELS,  9                  # 8 recursive expansions + mundane deployment
.equ HEAPMAX, 1 << 16            # heap entries (16 bytes each)
.equ INF,     1 << 62

.section .bss
.lcomm buf,    BUFSZ
.lcomm recptr, 256 * 8           # recursive template of each room, by name
.lcomm munptr, 256 * 8           # mundane layout of each room, by name
.lcomm names,  256               # room names in input order
.lcomm nnames, 8
.lcomm nr,     8                 # recursive template side
.lcomm nm,     8                 # mundane layout side
.lcomm tport,  4 * 8             # template door node ids (N E S W)
.lcomm mport,  4 * 8             # mundane door cell ids (N E S W)
.lcomm matA,   256 * 16 * 8      # [name][from][to] door distances
.lcomm matB,   256 * 16 * 8
.lcomm dist,   MAXN * MAXN * 4 * 8
.lcomm bfsq,   MAXN * MAXN * 8
.lcomm heap,   HEAPMAX * 16
.lcomm hsize,  8
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_bad:   .ascii "error: bad input\n"
.equ msg_bad_len, . - msg_bad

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
    mov rbx, rax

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

    # ---- parse: Room "X": / template / layout ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    xor r9d, r9d                     # number of rooms
parse_room:
    cmp rsi, r8
    jae parse_done
    cmp byte ptr [rsi], '"'
    je  got_quote
    inc rsi
    jmp parse_room
got_quote:
    movzx ebx, byte ptr [rsi + 1]    # room name
    lea rax, [rip + names]
    mov [rax + r9], bl
    inc r9
    add rsi, 2
1:  cmp rsi, r8                      # skip to end of the header line
    jae bad_input
    lodsb
    cmp al, 10
    jne 1b
    call skip_blank
    lea rax, [rip + recptr]
    mov [rax + rbx * 8], rsi
    call line_len
    mov [rip + nr], rcx
    inc rcx
    imul rcx, [rip + nr]
    add rsi, rcx                     # skip the template
    call skip_blank
    lea rax, [rip + munptr]
    mov [rax + rbx * 8], rsi
    call line_len
    mov [rip + nm], rcx
    inc rcx
    imul rcx, [rip + nm]
    add rsi, rcx                     # skip the layout
    jmp parse_room
parse_done:
    mov [rip + nnames], r9
    test r9, r9
    jz  bad_input
    mov rax, [rip + nr]
    test rax, rax
    jz  bad_input
    cmp rax, MAXN
    ja  bad_input
    mov rax, [rip + nm]
    test rax, rax
    jz  bad_input
    cmp rax, MAXN
    ja  bad_input

    # ---- door positions: mundane cells and template nodes ----
    mov rcx, [rip + nm]
    mov rdx, rcx
    shr rdx, 1                       # h
    lea rdi, [rip + mport]
    mov [rdi], rdx                   # N: (0, h)
    mov rax, rdx
    imul rax, rcx
    mov [rdi + 24], rax              # W: (h, 0)
    lea rax, [rax + rcx - 1]
    mov [rdi + 8], rax               # E: (h, n-1)
    lea rax, [rcx - 1]
    imul rax, rcx
    add rax, rdx
    mov [rdi + 16], rax              # S: (n-1, h)

    mov rcx, [rip + nr]
    mov rdx, rcx
    shr rdx, 1
    lea rdi, [rip + tport]
    lea rax, [rdx * 4]
    mov [rdi], rax                   # N: cell (0, h), door 0
    mov rax, rdx
    imul rax, rcx
    lea r10, [rax * 4 + 3]
    mov [rdi + 24], r10              # W: cell (h, 0), door 3
    lea rax, [rax + rcx - 1]
    lea r10, [rax * 4 + 1]
    mov [rdi + 8], r10               # E: cell (h, n-1), door 1
    lea rax, [rcx - 1]
    imul rax, rcx
    add rax, rdx
    lea r10, [rax * 4 + 2]
    mov [rdi + 16], r10              # S: cell (n-1, h), door 2

    # ---- level 0: BFS inside each mundane layout ----
    xor r13d, r13d                   # room index
lvl0_room:
    cmp r13, [rip + nnames]
    jae lvl0_done
    lea rax, [rip + names]
    movzx ebx, byte ptr [rax + r13]  # rbx = name
    lea rax, [rip + munptr]
    mov r12, [rax + rbx * 8]         # r12 = layout
    xor r14d, r14d                   # source door
lvl0_door:
    cmp r14, 4
    jae lvl0_next
    call bfs
    # matA[name][r14][q] = dist to door q
    mov rax, rbx
    shl rax, 7
    lea rdi, [rip + matA]
    add rdi, rax
    mov rax, r14
    shl rax, 5
    add rdi, rax                     # rdi = &mat[name][r14][0]
    xor ecx, ecx
1:  lea rax, [rip + mport]
    mov rax, [rax + rcx * 8]
    lea rdx, [rip + dist]
    mov rax, [rdx + rax * 8]
    mov [rdi + rcx * 8], rax
    inc rcx
    cmp rcx, 4
    jb  1b
    inc r14
    jmp lvl0_door
lvl0_next:
    inc r13
    jmp lvl0_room
lvl0_done:

    # ---- levels 1..LEVELS: Dijkstra over each recursive template ----
    lea rax, [rip + matA]
    mov [rip + curmat], rax
    lea rax, [rip + matB]
    mov [rip + nxtmat], rax
    mov qword ptr [rip + level], 0
lvl_loop:
    cmp qword ptr [rip + level], LEVELS
    jae lvl_done
    xor eax, eax
    mov [rip + roomi], rax
lvl_room:
    mov rax, [rip + roomi]
    cmp rax, [rip + nnames]
    jae lvl_next
    lea rdx, [rip + names]
    movzx ebx, byte ptr [rdx + rax]
    mov [rip + curname], rbx
    lea rdx, [rip + recptr]
    mov r12, [rdx + rbx * 8]         # r12 = template
    mov r13, [rip + curmat]          # r13 = previous level matrices
    xor eax, eax
    mov [rip + doori], rax
lvl_door:
    mov rax, [rip + doori]
    cmp rax, 4
    jae lvl_room_next
    lea rdx, [rip + tport]
    mov rax, [rdx + rax * 8]
    call dijkstra
    mov rdi, [rip + nxtmat]
    mov rax, [rip + curname]
    shl rax, 7
    add rdi, rax
    mov rax, [rip + doori]
    shl rax, 5
    add rdi, rax                     # rdi = &next[name][door][0]
    xor ecx, ecx
1:  lea rax, [rip + tport]
    mov rax, [rax + rcx * 8]
    lea rdx, [rip + dist]
    mov rax, [rdx + rax * 8]
    mov [rdi + rcx * 8], rax
    inc rcx
    cmp rcx, 4
    jb  1b
    inc qword ptr [rip + doori]
    jmp lvl_door
lvl_room_next:
    inc qword ptr [rip + roomi]
    jmp lvl_room
lvl_next:
    mov rax, [rip + curmat]
    mov rdx, [rip + nxtmat]
    mov [rip + curmat], rdx
    mov [rip + nxtmat], rax
    inc qword ptr [rip + level]
    jmp lvl_loop
lvl_done:
    # answer = cur['T'][W][E]
    mov rax, [rip + curmat]
    mov rax, [rax + 'T' * 128 + 3 * 32 + 1 * 8]
    mov rdx, INF
    cmp rax, rdx
    jae bad_input

    # ---- print rax in decimal ----
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
3:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 3b
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# skip_blank: advance rsi past newline characters (bounded by r8).
skip_blank:
    cmp rsi, r8
    jae bad_input
    cmp byte ptr [rsi], 10
    jne 1f
    inc rsi
    jmp skip_blank
1:  ret

# line_len: rcx = length of the line at rsi (up to '\n' or r8).
line_len:
    xor ecx, ecx
1:  lea rax, [rsi + rcx]
    cmp rax, r8
    jae 2f
    cmp byte ptr [rax], 10
    je  2f
    inc rcx
    jmp 1b
2:  ret

# bfs: layout r12 (side nm), source door r14. Fills dist[cell] (INF if
# unreachable). Clobbers rax, rcx, rdx, rsi, rdi, r8-r11, r15.
bfs:
    mov r15, [rip + nm]
    mov rcx, r15
    imul rcx, r15                    # cells
    lea rdi, [rip + dist]
    mov rax, INF
1:  mov [rdi + rcx * 8 - 8], rax
    dec rcx
    jnz 1b
    lea rax, [rip + mport]
    mov rax, [rax + r14 * 8]         # source cell
    mov qword ptr [rdi + rax * 8], 0
    lea rsi, [rip + bfsq]
    mov [rsi], rax
    xor r8d, r8d                     # head
    mov r9d, 1                       # tail
bfs_loop:
    cmp r8, r9
    jae bfs_done
    mov rax, [rsi + r8 * 8]
    inc r8
    mov r10, [rdi + rax * 8]
    inc r10                          # distance of neighbours
    xor edx, edx
    div r15                          # rax = row, rdx = col
    mov r11, rax
    # try the four neighbours: (r11 + dr, rdx + dc)
    test r11, r11
    jz  1f
    lea rax, [r11 - 1]
    mov rcx, rdx
    call bfs_visit
1:  lea rax, [r11 + 1]
    cmp rax, r15
    jae 2f
    mov rcx, rdx
    call bfs_visit
2:  test rdx, rdx
    jz  3f
    mov rax, r11
    lea rcx, [rdx - 1]
    call bfs_visit
3:  lea rcx, [rdx + 1]
    cmp rcx, r15
    jae bfs_loop
    mov rax, r11
    call bfs_visit
    jmp bfs_loop
bfs_done:
    ret

# bfs_visit: cell (rax, rcx) at distance r10, if open and unseen.
# Keeps rdx, r11. Clobbers rax, rcx.
bfs_visit:
    push rdx
    mov rdx, r15
    inc rdx
    imul rdx, rax
    add rdx, rcx
    cmp byte ptr [r12 + rdx], '.'
    jne 1f
    imul rax, r15
    add rax, rcx                     # cell id
    mov rdx, INF
    cmp [rdi + rax * 8], rdx
    jne 1f
    mov [rdi + rax * 8], r10
    mov [rsi + r9 * 8], rax
    inc r9
1:  pop rdx
    ret

# dijkstra: template r12 (side nr), matrices r13, source node rax.
# Node = cell * 4 + door (0 N, 1 E, 2 S, 3 W). Fills dist[node].
dijkstra:
    push rbx
    push rbp
    push r14
    push r15
    mov rbp, rax
    lea r15, [rip + dist]
    lea r14, [rip + heap]
    mov rcx, [rip + nr]
    imul rcx, rcx
    shl rcx, 2                       # nodes
    mov rax, INF
1:  mov [r15 + rcx * 8 - 8], rax
    dec rcx
    jnz 1b
    mov qword ptr [rip + hsize], 0
    xor eax, eax
    mov rdx, rbp
    call relax
dj_loop:
    # pop min -> rbx = d, rbp = node
    mov rcx, [rip + hsize]
    test rcx, rcx
    jz  dj_done
    dec rcx
    mov [rip + hsize], rcx
    mov rbx, [r14]
    mov rbp, [r14 + 8]
    mov rax, rcx
    shl rax, 4
    mov rdx, [r14 + rax + 8]         # last node
    mov rax, [r14 + rax]             # last dist
    xor esi, esi                     # i
sift_down:
    lea rdi, [rsi * 2 + 1]           # child
    cmp rdi, rcx
    jae sift_place
    lea r8, [rdi + 1]
    cmp r8, rcx
    jae 1f
    mov r9, rdi
    shl r9, 4
    mov r9, [r14 + r9]
    shl r8, 4
    cmp [r14 + r8], r9
    jae 1f
    inc rdi
1:  mov r8, rdi
    shl r8, 4
    cmp [r14 + r8], rax
    jae sift_place
    movdqu xmm0, [r14 + r8]
    mov r9, rsi
    shl r9, 4
    movdqu [r14 + r9], xmm0
    mov rsi, rdi
    jmp sift_down
sift_place:
    shl rsi, 4
    mov [r14 + rsi], rax
    mov [r14 + rsi + 8], rdx

    cmp rbx, [r15 + rbp * 8]
    ja  dj_loop                      # stale entry

    # cell, door, row, col
    mov r10, rbp
    and r10, 3                       # door
    mov rax, rbp
    shr rax, 2
    mov r9, rax                      # cell
    xor edx, edx
    div qword ptr [rip + nr]
    mov r11, rdx                     # col
    mov rcx, rax                     # row
    mov rdx, [rip + nr]
    inc rdx
    imul rdx, rcx
    add rdx, r11
    movzx eax, byte ptr [r12 + rdx]  # room name in this cell
    shl rax, 7
    add rax, r13
    mov rdx, r10
    shl rdx, 5
    add rax, rdx                     # &mat[name][door][0]
    push rcx                         # row
    push rax
    # moves to the other doors of this cell
    xor ecx, ecx
dj_inner:
    mov rax, [rsp]
    mov rax, [rax + rcx * 8]
    mov rdx, INF
    cmp rax, rdx
    jae 1f
    add rax, rbx
    lea rdx, [r9 * 4 + rcx]
    push rcx
    call relax
    pop rcx
1:  inc rcx
    cmp rcx, 4
    jb  dj_inner
    pop rax
    pop rcx                          # row
    # step through this door into the neighbouring cell
    lea rax, [rbx + 1]
    mov rdi, [rip + nr]
    cmp r10, 0
    je  dj_n
    cmp r10, 1
    je  dj_e
    cmp r10, 2
    je  dj_s
    test r11, r11                    # W
    jz  dj_loop
    lea rdx, [r9 * 4 - 4 + 1]
    call relax
    jmp dj_loop
dj_n:
    test rcx, rcx
    jz  dj_loop
    mov rdx, r9
    sub rdx, rdi
    lea rdx, [rdx * 4 + 2]
    call relax
    jmp dj_loop
dj_e:
    lea rdx, [r11 + 1]
    cmp rdx, rdi
    jae dj_loop
    lea rdx, [r9 * 4 + 4 + 3]
    call relax
    jmp dj_loop
dj_s:
    lea rdx, [rcx + 1]
    cmp rdx, rdi
    jae dj_loop
    lea rdx, [r9 + rdi]
    lea rdx, [rdx * 4]
    call relax
    jmp dj_loop
dj_done:
    pop r15
    pop r14
    pop rbp
    pop rbx
    ret

# relax: node rdx reached with distance rax; update and push if better.
# Uses r14 = heap, r15 = dist. Clobbers rcx, rsi, rdi, xmm0.
relax:
    cmp rax, [r15 + rdx * 8]
    jae 2f
    mov [r15 + rdx * 8], rax
    mov rcx, [rip + hsize]
    cmp rcx, HEAPMAX
    jae bad_input
    lea rsi, [rcx + 1]
    mov [rip + hsize], rsi
sift_up:
    test rcx, rcx
    jz  1f
    lea rsi, [rcx - 1]
    shr rsi, 1                       # parent
    mov rdi, rsi
    shl rdi, 4
    cmp [r14 + rdi], rax
    jbe 1f
    movdqu xmm0, [r14 + rdi]
    shl rcx, 4
    movdqu [r14 + rcx], xmm0
    mov rcx, rsi
    jmp sift_up
1:  shl rcx, 4
    mov [r14 + rcx], rax
    mov [r14 + rcx + 8], rdx
2:  ret

usage:
    lea rsi, [rip + msg_usage]
    mov edx, msg_usage_len
    jmp die
open_failed:
    lea rsi, [rip + msg_open]
    mov edx, msg_open_len
    jmp die
bad_input:
    lea rsi, [rip + msg_bad]
    mov edx, msg_bad_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall

.section .bss
.lcomm curmat,  8
.lcomm nxtmat,  8
.lcomm level,   8
.lcomm roomi,   8
.lcomm doori,   8
.lcomm curname, 8
