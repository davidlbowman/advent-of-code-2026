# Advent of Code 2026 - Day 10, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Broadcast moves: one instruction moves every robot of a region at once.
# Each robot lives in its own walled pocket, so a region is a product of
# small per-robot automata. Search the product with A*:
#   1. flood-fill each robot's pocket, number its cells, build a move table;
#   2. for every pair of robots, BFS backwards over the pair product from
#      (shelter, shelter) - the exact pair distance is a consistent lower
#      bound for the whole group;
#   3. A* over packed states, h = max pair distance, bucket queue by f.
# Multiply the per-region answers.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20                  # input bytes
.equ MAXR,  32                       # robots per region
.equ MAXC,  1 << 16                  # cells per pocket (u16 indices)
.equ NXTSZ, 1 << 22                  # region cells * 4
.equ PTSZ,  1 << 25                  # pair-table entries (u16)
.equ PQSZ,  1 << 25                  # pair BFS queue (u32)
.equ MAXF,  1 << 16                  # f buckets
.equ POOLN, 1 << 22                  # A* queue entries
.equ HB,    22                       # log2 hash slots
.equ INF,   0xFFFF

.section .bss
.lcomm buf,    BUFSZ
.lcomm owner,  BUFSZ * 4             # pocket id per byte
.lcomm cidx,   BUFSZ * 4             # local cell index per byte
.lcomm clist,  MAXC * 4              # pocket cell positions
.lcomm nxt,    NXTSZ * 2             # [(nbase+cell)*4+dir] -> cell
.lcomm pstart, (NXTSZ + 1) * 4       # CSR of predecessors
.lcomm pfill,  (NXTSZ + 1) * 4
.lcomm plist,  NXTSZ * 4
.lcomm ncells, MAXR * 4
.lcomm shel,   MAXR * 4
.lcomm nbase,  MAXR * 4
.lcomm ptoff,  MAXR * MAXR * 4
.lcomm pt,     PTSZ * 2
.lcomm pq,     PQSZ * 4
.lcomm heads,  MAXF * 4
.lcomm pool,   POOLN * 16            # key q, g d, next d
.lcomm htab,   (1 << HB) * 16        # key q, g d, tag d
.lcomm cur,    MAXR * 4
.lcomm st2,    MAXR * 4
.lcomm offs,   32
.lcomm outbuf, 32
.lcomm vlen,   8
.lcomm vs,     8
.lcomm ve,     8
.lcomm vn,     8
.lcomm vtotal, 8
.lcomm vgid,   8
.lcomm vprod,  8
.lcomm vtag,   8
.lcomm vbits,  8
.lcomm vpool,  8
.lcomm pi_,    8
.lcomm pj_,    8
.lcomm poff,   8
.lcomm pbj,    8
.lcomm paend,  8
.lcomm vg,     8

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: region too large\n"
.equ msg_big_len, . - msg_big
msg_none:  .ascii "error: no solution\n"
.equ msg_none_len, . - msg_none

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

    mov [rip + vlen], rbp
    mov qword ptr [rip + vprod], 1
    xor r12d, r12d                   # r12 = region start

region:
    mov r15, [rip + vlen]
    lea r8, [rip + buf]
1:  cmp r12, r15
    jae print
    cmp byte ptr [r8 + r12], 10
    jne 2f
    inc r12
    jmp 1b

2:  mov rcx, r12                     # stride = first line length + 1
3:  cmp rcx, r15
    jae 4f
    cmp byte ptr [r8 + rcx], 10
    je  4f
    inc rcx
    jmp 3b
4:  mov rbx, rcx
    sub rbx, r12
    inc rbx
5:  cmp rcx, r15                     # end: '\n' followed by '\n' or EOF
    jae 6f
    cmp byte ptr [r8 + rcx], 10
    jne 7f
    lea rax, [rcx + 1]
    cmp rax, r15
    jae 6f
    cmp byte ptr [r8 + rax], 10
    je  6f
7:  inc rcx
    jmp 5b
6:  mov [rip + vs], r12
    mov [rip + ve], rcx
    lea rax, [rip + offs]
    mov qword ptr [rax], 1
    mov qword ptr [rax + 8], -1
    mov [rax + 16], rbx
    neg rbx
    mov [rax + 24], rbx
    inc qword ptr [rip + vtag]

    call setup_robots
    call build_preds
    call build_pairs
    call astar
    mov rcx, [rip + vprod]
    imul rcx, rax
    mov [rip + vprod], rcx
    mov r12, [rip + ve]
    jmp region

# ---------------------------------------------------------------------
# Flood-fill every robot's pocket; fill ncells, shel, nbase, nxt, vn, vtotal.
setup_robots:
    lea r12, [rip + buf]
    lea r13, [rip + owner]
    lea r15, [rip + cidx]
    lea rsi, [rip + clist]
    xor r14d, r14d                   # robot count
    xor r10d, r10d                   # cells so far
    mov rcx, [rip + vs]
sr_scan:
    cmp rcx, [rip + ve]
    jae sr_done
    cmp byte ptr [r12 + rcx], '@'
    jne sr_next
    cmp r14, MAXR
    jae too_big
    lea rax, [rip + nbase]
    mov [rax + r14*4], r10d
    inc qword ptr [rip + vgid]
    mov r9, [rip + vgid]
    mov [rsi], ecx
    mov [r13 + rcx*4], r9d
    mov dword ptr [r15 + rcx*4], 0
    mov r8d, 1                       # cells found
    xor edi, edi                     # flood head
fl_loop:
    cmp rdi, r8
    jae fl_done
    mov eax, [rsi + rdi*4]
    inc rdi
    xor edx, edx
fl_dir:
    lea rbx, [rip + offs]
    mov r11, [rbx + rdx*8]
    add r11, rax
    cmp byte ptr [r12 + r11], '#'
    je  fl_skip
    cmp [r13 + r11*4], r9d
    je  fl_skip
    cmp r8, MAXC
    jae too_big
    mov [r13 + r11*4], r9d
    mov [r15 + r11*4], r8d
    mov [rsi + r8*4], r11d
    inc r8
fl_skip:
    inc edx
    cmp edx, 4
    jb  fl_dir
    jmp fl_loop
fl_done:
    lea rax, [rip + ncells]
    mov [rax + r14*4], r8d
    lea rax, [r10 + r8]
    shl rax, 2
    cmp rax, NXTSZ
    ja  too_big
    xor edi, edi                     # k = local cell
nx_cell:
    mov eax, [rsi + rdi*4]           # position
    cmp byte ptr [r12 + rax], 'S'
    jne 8f
    lea rbx, [rip + shel]
    mov [rbx + r14*4], edi
8:  xor edx, edx
nx_dir:
    lea rbx, [rip + offs]
    mov r11, [rbx + rdx*8]
    add r11, rax
    mov ebx, edi                     # blocked: stay
    cmp byte ptr [r12 + r11], '#'
    je  9f
    mov ebx, [r15 + r11*4]
9:  lea r11, [r10 + rdi]
    lea r11, [rdx + r11*4]
    lea rbp, [rip + nxt]
    mov [rbp + r11*2], bx
    inc edx
    cmp edx, 4
    jb  nx_dir
    inc rdi
    cmp rdi, r8
    jb  nx_cell
    add r10, r8
    inc r14
sr_next:
    inc rcx
    jmp sr_scan
sr_done:
    mov [rip + vn], r14
    mov [rip + vtotal], r10
    ret

# ---------------------------------------------------------------------
# Predecessor lists: for key (nbase+c)*4+d, every local a with nxt(a,d)=c.
build_preds:
    mov rcx, [rip + vtotal]
    shl rcx, 2                       # K
    lea rdi, [rip + pstart]
    lea rdx, [rcx + 1]
    xor eax, eax
10: mov dword ptr [rdi + rax*4], 0
    inc rax
    cmp rax, rdx
    jb  10b
    lea rsi, [rip + nxt]
    xor eax, eax                     # count: pstart[k+1]++
11: cmp rax, rcx
    jae 12f
    movzx r8d, word ptr [rsi + rax*2]   # target local cell
    mov r9, rax                      # rebuild key (nbase + c)*4 + d
    shr r9, 2                        # nbase + a
    movzx r10d, word ptr [rsi + rax*2]
    mov r11, rax
    and r11, 3                       # d
    # global cell of a = r9; local a = r9 - nbase; target global = r9 - a + c
    call local_of                    # r9 -> rbx = local a
    sub r9, rbx
    add r9, r8
    lea r9, [r11 + r9*4]
    inc dword ptr [rdi + r9*4 + 4]
    inc rax
    jmp 11b
12: xor eax, eax                     # prefix sums, copy to pfill
    lea r8, [rip + pfill]
13: mov r9d, [rdi + rax*4]
    mov [r8 + rax*4], r9d
    cmp rax, rcx
    jae 14f
    add [rdi + rax*4 + 4], r9d
    inc rax
    jmp 13b
14: lea r12, [rip + plist]
    xor eax, eax
15: cmp rax, rcx
    jae 16f
    movzx r10d, word ptr [rsi + rax*2]
    mov r9, rax
    shr r9, 2
    mov r11, rax
    and r11, 3
    call local_of
    mov r13, rbx                     # local a
    sub r9, rbx
    add r9, r10
    lea r9, [r11 + r9*4]
    mov edx, [r8 + r9*4]
    mov [r12 + rdx*4], r13d
    inc dword ptr [r8 + r9*4]
    inc rax
    jmp 15b
16: ret

# r9 = global cell -> rbx = local index (global - nbase of its robot)
local_of:
    push rcx
    lea rbx, [rip + nbase]
    mov rcx, [rip + vn]
17: dec rcx
    mov edx, [rbx + rcx*4]
    cmp r9, rdx
    jb  17b
    mov rbx, r9
    sub rbx, rdx
    pop rcx
    ret

# ---------------------------------------------------------------------
# Exact pair distances by backward BFS from (shelter_i, shelter_j).
build_pairs:
    mov qword ptr [rip + poff], 0
    mov qword ptr [rip + pi_], 0
bp_i:
    mov rax, [rip + pi_]
    cmp rax, [rip + vn]
    jae bp_done
    lea rcx, [rax + 1]
    mov [rip + pj_], rcx
bp_j:
    mov rcx, [rip + pj_]
    cmp rcx, [rip + vn]
    jae bp_inext
    mov rax, [rip + pi_]
    mov rdx, rax
    shl rdx, 5                       # i * MAXR
    add rdx, rcx
    mov r8, [rip + poff]
    lea r9, [rip + ptoff]
    mov [r9 + rdx*4], r8d
    lea r9, [rip + ncells]
    mov r10d, [r9 + rax*4]           # ni
    mov r14d, [r9 + rcx*4]           # nj
    mov rdx, r10
    imul rdx, r14                    # size
    lea r11, [r8 + rdx]
    cmp r11, PTSZ
    ja  too_big
    mov [rip + poff], r11
    lea r12, [rip + pt]
    lea r12, [r12 + r8*2]            # table base
    xor r11d, r11d
18: mov word ptr [r12 + r11*2], INF
    inc r11
    cmp r11, rdx
    jb  18b
    lea r9, [rip + shel]
    mov r11d, [r9 + rax*4]
    imul r11, r14
    mov r9d, [r9 + rcx*4]
    add r11, r9                      # start
    mov word ptr [r12 + r11*2], 0
    lea r13, [rip + pq]
    mov [r13], r11d
    lea r9, [rip + nbase]
    mov ecx, [r9 + rcx*4]
    mov [rip + pbj], rcx
    mov eax, [r9 + rax*4]
    mov [rip + vg], rax              # nbase_i
    lea r15, [rip + plist]
    lea r11, [rip + pstart]
    xor ebx, ebx                     # head
    mov ebp, 1                       # tail
bp_pop:
    cmp rbx, rbp
    jae bp_jnext
    mov eax, [r13 + rbx*4]
    inc rbx
    movzx r8d, word ptr [r12 + rax*2]
    inc r8d                          # v
    xor edx, edx
    div r14                          # rax = a, rdx = b
    add rax, [rip + vg]
    lea r9, [rax*4]                  # ga
    add rdx, [rip + pbj]
    lea r10, [rdx*4]                 # gb
    xor esi, esi                     # d
bp_dir:
    lea rax, [r9 + rsi]
    mov edi, [r11 + rax*4]
    mov eax, [r11 + rax*4 + 4]
    mov [rip + paend], rax
bp_pa:
    cmp rdi, [rip + paend]
    jae bp_dnext
    mov eax, [r15 + rdi*4]
    imul rax, r14                    # p * nj
    lea rdx, [r10 + rsi]
    mov ecx, [r11 + rdx*4]
    mov edx, [r11 + rdx*4 + 4]
bp_pb:
    cmp rcx, rdx
    jae bp_panext
    push rax
    add eax, [r15 + rcx*4]           # y
    cmp word ptr [r12 + rax*2], INF
    jne 19f
    mov [r12 + rax*2], r8w
    mov [r13 + rbp*4], eax
    inc rbp
19: pop rax
    inc rcx
    jmp bp_pb
bp_panext:
    inc rdi
    jmp bp_pa
bp_dnext:
    inc esi
    cmp esi, 4
    jb  bp_dir
    jmp bp_pop
bp_jnext:
    inc qword ptr [rip + pj_]
    jmp bp_j
bp_inext:
    inc qword ptr [rip + pi_]
    jmp bp_i
bp_done:
    ret

# ---------------------------------------------------------------------
# h(st2) -> eax (INF if some pair cannot finish). Clobbers rcx, rdx, rsi, rdi, r8-r11.
heur:
    xor eax, eax
    xor ecx, ecx                     # i
    lea r8, [rip + st2]
    lea r9, [rip + ptoff]
    lea r10, [rip + ncells]
    lea r11, [rip + pt]
h_i:
    cmp rcx, [rip + vn]
    jae h_done
    lea rsi, [rcx + 1]               # j
h_j:
    cmp rsi, [rip + vn]
    jae h_inext
    mov rdx, rcx
    shl rdx, 5
    add rdx, rsi
    mov edi, [r9 + rdx*4]            # base
    mov edx, [r8 + rcx*4]
    imul edx, [r10 + rsi*4]
    add edx, [r8 + rsi*4]
    add rdi, rdx
    movzx edx, word ptr [r11 + rdi*2]
    cmp edx, INF
    je  h_inf
    cmp edx, eax
    cmovA eax, edx
    inc rsi
    jmp h_j
h_inext:
    inc rcx
    jmp h_i
h_inf:
    mov eax, INF
h_done:
    ret

# rax = key -> rbx = slot address (existing or empty). Clobbers rdx, rcx.
hfind:
    mov rdx, 0x9E3779B97F4A7C15
    mov rbx, rax
    imul rbx, rdx
    shr rbx, 64 - HB
    lea rcx, [rip + htab]
    mov rdx, [rip + vtag]
20: push rbx
    shl rbx, 4
    add rbx, rcx
    cmp [rbx + 12], edx
    jne 21f
    cmp [rbx], rax
    je  21f
    pop rbx
    inc rbx
    and rbx, (1 << HB) - 1
    jmp 20b
21: add rsp, 8
    ret

# push key rax, g r8d, f r9d. Clobbers rbx, rcx, rdx, r10.
apush:
    cmp r9d, MAXF
    jae 23f
    call hfind
    mov rdx, [rip + vtag]
    cmp [rbx + 12], edx
    jne 22f
    cmp [rbx + 8], r8d
    jbe 23f
22: mov [rbx], rax
    mov [rbx + 8], r8d
    mov [rbx + 12], edx
    mov r10, [rip + vpool]
    cmp r10, POOLN
    jae too_big
    inc qword ptr [rip + vpool]
    lea rcx, [rip + pool]
    shl r10, 4
    add rcx, r10
    shr r10, 4
    mov [rcx], rax
    mov [rcx + 8], r8d
    lea rdx, [rip + heads]
    mov ebx, [rdx + r9*4]
    mov [rcx + 12], ebx
    mov [rdx + r9*4], r10d
23: ret

# st2 -> rax packed key
pack:
    xor eax, eax
    mov rdx, [rip + vn]
    lea rsi, [rip + st2]
    mov rcx, [rip + vbits]
24: dec rdx
    js  25f
    shl rax, cl
    mov edi, [rsi + rdx*4]
    or  rax, rdi
    jmp 24b
25: ret

# ---------------------------------------------------------------------
# A* over the product of pockets. Returns rax = fewest broadcasts.
astar:
    lea rsi, [rip + ncells]          # bits per cell index
    xor eax, eax
    xor ecx, ecx
26: cmp rcx, [rip + vn]
    jae 27f
    mov edx, [rsi + rcx*4]
    cmp edx, eax
    cmova eax, edx
    inc rcx
    jmp 26b
27: dec eax
    mov ecx, 1
28: shr eax, 1
    jz  29f
    inc ecx
    jmp 28b
29: mov [rip + vbits], rcx
    imul rcx, [rip + vn]
    cmp rcx, 64
    ja  too_big

    lea rdi, [rip + heads]
    mov eax, -1
    mov ecx, MAXF
    rep stosd
    mov qword ptr [rip + vpool], 0

    lea rdi, [rip + st2]             # start: every robot at local cell 0
    xor eax, eax
    mov ecx, MAXR
    rep stosd
    call heur
    cmp eax, INF
    je  no_solution
    mov r9d, eax
    mov r15, rax                     # r15 = current f
    xor eax, eax
    xor r8d, r8d
    call apush

as_pop:
    lea rdx, [rip + heads]
30: cmp r15, MAXF
    jae no_solution
    cmp dword ptr [rdx + r15*4], -1
    jne 31f
    inc r15
    jmp 30b
31: mov ecx, [rdx + r15*4]
    lea rbx, [rip + pool]
    shl rcx, 4
    add rbx, rcx
    mov ecx, [rbx + 12]
    mov [rdx + r15*4], ecx
    mov rax, [rbx]                   # key
    mov r12d, [rbx + 8]              # g
    mov r13, rax
    call hfind
    cmp [rbx + 8], r12d
    jb  as_pop                       # stale entry

    # unpack into st, test goal
    mov rax, r13
    mov rcx, [rip + vbits]
    mov r10, 1
    shl r10, cl
    dec r10
    lea rsi, [rip + cur]
    lea rdi, [rip + shel]
    xor edx, edx                     # i
    mov r11d, 1                      # goal flag
32: cmp rdx, [rip + vn]
    jae 33f
    mov rbx, rax
    and rbx, r10
    mov [rsi + rdx*4], ebx
    cmp ebx, [rdi + rdx*4]
    je  34f
    xor r11d, r11d
34: shr rax, cl
    inc rdx
    jmp 32b
33: test r11d, r11d
    jz  35f
    mov eax, r12d
    ret

35: xor r14d, r14d                   # direction
as_dir:
    lea rsi, [rip + cur]
    lea rdi, [rip + st2]
    lea r8, [rip + nbase]
    lea r9, [rip + nxt]
    xor ecx, ecx
36: cmp rcx, [rip + vn]
    jae 37f
    mov eax, [r8 + rcx*4]
    add eax, [rsi + rcx*4]
    lea rax, [r14 + rax*4]
    movzx eax, word ptr [r9 + rax*2]
    mov [rdi + rcx*4], eax
    inc rcx
    jmp 36b
37: call heur
    cmp eax, INF
    je  38f
    lea r9d, [r12d + 1]
    add r9d, eax                     # f
    call pack
    lea r8d, [r12d + 1]              # g
    call apush
38: inc r14d
    cmp r14d, 4
    jb  as_dir
    jmp as_pop

# ---------------------------------------------------------------------
print:
    mov rax, [rip + vprod]
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
39: xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 39b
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
    lea rsi, [rip + msg_big]
    mov edx, msg_big_len
    jmp die
no_solution:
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
