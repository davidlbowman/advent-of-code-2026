# Advent of Code 2026 - Day 10, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Each robot sits in its own walled-off pocket with exactly one shelter,
# so a region's cost is the sum of robot-to-shelter distances. Per region,
# run a multi-source BFS from the shelters directly over the input buffer
# (neighbours are +-1 and +-line stride), sum the distances at the robots,
# and multiply the region sums together.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20

.section .bss
.lcomm buf,    BUFSZ
.lcomm dist,   BUFSZ * 4
.lcomm queue,  BUFSZ * 4
.lcomm outbuf, 32

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open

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

    mov r15, rbp                     # r15 = length
    lea r8,  [rip + buf]
    lea r9,  [rip + dist]
    lea r10, [rip + queue]
    mov r14d, 1                      # r14 = product
    xor r12d, r12d                   # r12 = region start

region:
    cmp r12, r15
    jae print
    cmp byte ptr [r8 + r12], 10
    jne 1f
    inc r12
    jmp region

1:  # stride = first line length + 1
    mov rcx, r12
2:  cmp rcx, r15
    jae 3f
    cmp byte ptr [r8 + rcx], 10
    je  3f
    inc rcx
    jmp 2b
3:  mov rbx, rcx
    sub rbx, r12
    inc rbx                          # rbx = stride

    # region end r13: first '\n' followed by '\n' or EOF
4:  cmp rcx, r15
    jae 5f
    cmp byte ptr [r8 + rcx], 10
    jne 6f
    lea rax, [rcx + 1]
    cmp rax, r15
    jae 5f
    cmp byte ptr [r8 + rax], 10
    je  5f
6:  inc rcx
    jmp 4b
5:  mov r13, rcx

    # init distances, enqueue shelters
    xor edi, edi                     # rdi = queue tail
    mov rcx, r12
7:  cmp rcx, r13
    jae 8f
    mov dword ptr [r9 + rcx*4], -1
    cmp byte ptr [r8 + rcx], 'S'
    jne 9f
    mov dword ptr [r9 + rcx*4], 0
    mov [r10 + rdi*4], ecx
    inc rdi
9:  inc rcx
    jmp 7b

8:  # BFS
    xor esi, esi                     # rsi = queue head
bfs:
    cmp rsi, rdi
    jae bfs_done
    mov ecx, [r10 + rsi*4]
    inc rsi
    mov edx, [r9 + rcx*4]
    inc edx                          # edx = next distance
    lea rax, [rcx + 1]
    call visit
    lea rax, [rcx - 1]
    call visit
    lea rax, [rcx + rbx]
    call visit
    mov rax, rcx
    sub rax, rbx
    call visit
    jmp bfs

bfs_done:
    xor eax, eax                     # sum distances at robots
    mov rcx, r12
10: cmp rcx, r13
    jae 11f
    cmp byte ptr [r8 + rcx], '@'
    jne 12f
    mov edx, [r9 + rcx*4]
    add rax, rdx
12: inc rcx
    jmp 10b
11: imul r14, rax
    mov r12, r13
    jmp region

# visit cell rax with distance edx (rdi = queue tail)
visit:
    cmp rax, r12
    jb  13f
    cmp rax, r13
    jae 13f
    mov r11b, [r8 + rax]
    cmp r11b, '#'
    je  13f
    cmp r11b, 10
    je  13f
    cmp dword ptr [r9 + rax*4], -1
    jne 13f
    mov [r9 + rax*4], edx
    mov [r10 + rdi*4], eax
    inc rdi
13: ret

print:
    mov rax, r14
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10
    mov ecx, 10
14: xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 14b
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
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
