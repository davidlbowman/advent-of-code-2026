# Advent of Code 2026 - Day 8, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Grow the seed: step N appends letters N..2N-1 reversed. Print the password slice.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 16          # max input size
.equ STRSZ, 1 << 26          # max generated string length

.section .bss
.lcomm buf, BUFSZ
.lcomm str, STRSZ

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_bad:   .ascii "error: bad input\n"
.equ msg_bad_len, . - msg_bad
msg_big:   .ascii "error: password out of range\n"
.equ msg_big_len, . - msg_big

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

    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea rdi, [rip + str]

    # ---- seed: letters after the first ':' ----
find_colon:
    cmp rsi, r8
    jae bad_input
    lodsb
    cmp al, ':'
    jne find_colon
skip_sp:
    cmp rsi, r8
    jae bad_input
    cmp byte ptr [rsi], ' '
    jne seed_loop
    inc rsi
    jmp skip_sp
seed_loop:
    cmp rsi, r8
    jae seed_done
    movzx eax, byte ptr [rsi]
    cmp al, 'A'
    jb  seed_done
    mov [rdi], al
    inc rdi
    inc rsi
    jmp seed_loop
seed_done:
    lea r12, [rip + str]
    sub rdi, r12                     # rdi = seed length
    mov r12, rdi                     # r12 = current length
    test r12, r12
    jz  bad_input

    # ---- two numbers: start (r13), length (r14) ----
    call parse_num
    mov r13, rax
    call parse_num
    mov r14, rax
    test r13, r13
    jz  bad_input
    test r14, r14
    jz  bad_input
    lea r15, [r13 + r14 - 1]         # length needed
    cmp r15, STRSZ
    ja  too_big

    # ---- extend ----
    lea rbx, [rip + str]
    mov ecx, 1                       # step N
grow:
    cmp r12, r15
    jae grown
    lea rax, [rcx * 2 - 1]           # need letters up to 2N-1
    cmp rax, r12
    ja  bad_input
    lea rax, [r12 + rcx]
    cmp rax, STRSZ
    ja  too_big
    lea rsi, [rbx + rcx * 2 - 2]     # last source letter (index 2N-2)
    lea rdi, [rbx + r12]             # append position
    mov rdx, rcx
1:  mov al, [rsi]
    mov [rdi], al
    dec rsi
    inc rdi
    dec rdx
    jnz 1b
    add r12, rcx
    inc rcx
    jmp grow
grown:
    # ---- print str[start-1 .. start-1+len) + '\n' ----
    lea rsi, [rbx + r13 - 1]
    mov byte ptr [rsi + r14], 10
    lea rdx, [r14 + 1]
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# parse_num: skip to the next digit run in [rsi, r8), return value in rax
parse_num:
    xor eax, eax
2:  cmp rsi, r8
    jae bad_input
    movzx edx, byte ptr [rsi]
    sub edx, '0'
    cmp edx, 9
    jbe 3f
    inc rsi
    jmp 2b
3:  cmp rsi, r8
    jae 4f
    movzx edx, byte ptr [rsi]
    sub edx, '0'
    cmp edx, 9
    ja  4f
    imul rax, rax, 10
    add rax, rdx
    inc rsi
    jmp 3b
4:  ret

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
    jmp die
too_big:
    lea rsi, [rip + msg_big]
    mov edx, msg_big_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
