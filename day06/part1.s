# Advent of Code 2026 - Day 6, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Build the undirected grid graph from "id-a,b,c" lines, then BFS from every
# light; the middle of the square grid is the light with minimum eccentricity.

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
.lcomm seen,   MAXID * 4            # BFS stamp per id
.lcomm queue,  MAXID * 8            # (id, dist) pairs
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: light ID too large\n"
.equ msg_big_len, . - msg_big
msg_deg:   .ascii "error: light with more than 4 neighbours\n"
.equ msg_deg_len, . - msg_deg
msg_empty: .ascii "error: no lights\n"
.equ msg_empty_len, . - msg_empty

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

    # ---- BFS from every light, keep the one with smallest eccentricity ----
    # r9 adj, r10 deg, r11 seen, r12 source, r14 best ecc, r15 best id, ebp stamp
bfs_all:
    lea r11, [rip + seen]
    mov r14d, -1
    mov r15, -1
    xor ebp, ebp
    xor r12d, r12d
src_loop:
    cmp r12, MAXID
    jae src_done
    cmp byte ptr [r10 + r12], 0
    je  src_next
    inc ebp
    lea rsi, [rip + queue]           # head
    mov rdi, rsi                     # tail
    mov dword ptr [r11 + r12 * 4], ebp
    mov qword ptr [rdi], r12         # (id = src, dist = 0)
    add rdi, 8
    xor ecx, ecx
bfs:
    cmp rsi, rdi
    jae bfs_done
    mov eax, dword ptr [rsi]         # node
    mov ecx, dword ptr [rsi + 4]     # its distance
    add rsi, 8
    mov r13, rax
    shl r13, 4
    add r13, r9                      # &adj[node][0]
    movzx edx, byte ptr [r10 + rax]
    lea r8d, [rcx + 1]               # neighbour distance
3:  test edx, edx
    jz  bfs
    dec edx
    mov ebx, dword ptr [r13 + rdx * 4]
    cmp dword ptr [r11 + rbx * 4], ebp
    je  3b
    mov dword ptr [r11 + rbx * 4], ebp
    mov dword ptr [rdi], ebx
    mov dword ptr [rdi + 4], r8d
    add rdi, 8
    jmp 3b
bfs_done:                            # ecx = distance of last node = eccentricity
    cmp ecx, r14d
    jae src_next
    mov r14d, ecx
    mov r15, r12
src_next:
    inc r12
    jmp src_loop
src_done:
    test r15, r15
    js  no_lights
    mov rax, r15

    # ---- print rax in decimal ----
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10           # '\n'
    mov ecx, 10
4:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 4b
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi                     # length
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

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
no_lights:
    lea rsi, [rip + msg_empty]
    mov edx, msg_empty_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
