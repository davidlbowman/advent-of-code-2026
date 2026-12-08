# Advent of Code 2026 - Day 8, Part 2
# x86-64 Linux, raw syscalls, no libc.
# Same string as part 1, but the start is shifted by 1e14: trace each letter back
# through the steps that copied it instead of building the string.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 16          # max input size
.equ STRSZ, 1 << 16          # max seed length
.equ START_SHIFT, 100000000000000  # added to the password start

.section .bss
.lcomm buf, BUFSZ
.lcomm str, STRSZ

.section .rodata
msg_usage: .ascii "usage: part2 <input-file>\n"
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
    lea r9, [rdi + STRSZ]            # end of seed buffer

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
    cmp rdi, r9
    jae too_big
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
    mov rax, START_SHIFT
    add r13, rax                     # shifted start (1-indexed)
    dec r13                          # 0-indexed
    cmp r14, BUFSZ - 1
    ja  too_big

    # ---- resolve each password letter back to a seed letter ----
    # Step N's block starts at S(N) = L0 + N(N-1)/2 and holds letters
    # 2N-2 down to N-1, so offset i in it maps to position 2N-2-i.
    lea rbx, [rip + str]
    lea r15, [rip + buf]             # output reuses the input buffer
    xor r9d, r9d                     # k
letter:
    cmp r9, r14
    jae print
    lea rdi, [r13 + r9]              # p
resolve:
    cmp rdi, r12
    jb  found
    # largest N in [1, 2^31] with S(N) <= p
    mov r10d, 1                      # lo (S(1) = L0 <= p)
    mov r11, 1 << 31                 # hi
bs:
    cmp r10, r11
    jae bs_done
    lea rcx, [r10 + r11 + 1]
    shr rcx, 1                       # mid
    lea rax, [rcx - 1]
    imul rax, rcx
    shr rax, 1
    add rax, r12                     # S(mid)
    cmp rax, rdi
    ja  1f
    mov r10, rcx
    jmp bs
1:  lea r11, [rcx - 1]
    jmp bs
bs_done:
    lea rax, [r10 - 1]
    imul rax, r10
    shr rax, 1
    add rax, r12                     # S(N)
    sub rdi, rax                     # i
    lea rax, [r10 * 2 - 2]
    sub rax, rdi
    mov rdi, rax                     # p = 2N-2-i
    jmp resolve
found:
    mov al, [rbx + rdi]
    mov [r15 + r9], al
    inc r9
    jmp letter
print:
    mov byte ptr [r15 + r14], 10
    mov rsi, r15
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
