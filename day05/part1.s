# Advent of Code 2026 - Day 5, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Breadth-first search over displayed values from 0, up to three button
# presses deep; sum every distinct value seen.

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ,    1 << 16       # max input size
.equ MAXBTN,   64
.equ MAXVALS,  1 << 20
.equ DEPTH,    3

# button kinds
.equ B_APPEND, 0             # a = number, b = 10^digits(a)
.equ B_MUL,    1             # a = factor
.equ B_DIV,    2             # a = divisor
.equ B_REPL,   3             # a = digit to replace, b = replacement, c = 10^digits(b)
.equ B_OCT,    4
.equ B_BKSP,   5

.section .bss
.lcomm buf,     BUFSZ
.lcomm buttons, MAXBTN * 32  # kind, a, b, c (qwords)
.lcomm vals,    MAXVALS * 8  # BFS queue, doubles as the set of seen values
.lcomm outbuf,  32

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_parse: .ascii "error: unrecognised button\n"
.equ msg_parse_len, . - msg_parse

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

    # ---- parse buttons ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea rdi, [rip + buttons]         # rdi = next button slot
    xor r12d, r12d                   # r12 = button count
parse:
    cmp rsi, r8
    jae parse_done
    mov al, [rsi]
    inc rsi
    cmp al, '['
    jne parse
    cmp r12, MAXBTN
    jae parse_error
    mov al, [rsi]
    cmp al, 'o'
    je  p_oct
    cmp al, 'b'
    je  p_bksp
    cmp al, '*'
    je  p_mul
    cmp al, '/'
    je  p_div
    call read_num                    # rax = A, rdx = 10^digits
    test rcx, rcx
    jz  parse_error
    cmp byte ptr [rsi], '-'
    je  p_repl
    mov qword ptr [rdi], B_APPEND
    mov [rdi + 8], rax
    mov [rdi + 16], rdx
    jmp p_next
p_repl:
    cmp rdx, 10                      # only single-digit A is supported
    jne parse_error
    mov [rdi + 8], rax
    add rsi, 2                       # skip "->"
    call read_num
    test rcx, rcx
    jz  parse_error
    mov qword ptr [rdi], B_REPL
    mov [rdi + 16], rax
    mov [rdi + 24], rdx
    jmp p_next
p_oct:
    mov qword ptr [rdi], B_OCT
    jmp p_next
p_bksp:
    mov qword ptr [rdi], B_BKSP
    jmp p_next
p_mul:
    inc rsi
    call read_num
    test rcx, rcx
    jz  parse_error
    mov qword ptr [rdi], B_MUL
    mov [rdi + 8], rax
    jmp p_next
p_div:
    inc rsi
    call read_num
    test rcx, rcx
    jz  parse_error
    test rax, rax
    jz  parse_error                  # division by zero
    mov qword ptr [rdi], B_DIV
    mov [rdi + 8], rax
p_next:
    add rdi, 32
    inc r12
    # skip to the closing bracket
1:  cmp rsi, r8
    jae parse_done
    mov al, [rsi]
    inc rsi
    cmp al, ']'
    jne 1b
    jmp parse
parse_done:

    # ---- BFS ----
    lea r13, [rip + vals]
    mov qword ptr [r13], 0           # start at 0
    mov r14d, 1                      # r14 = number of values
    xor ebx, ebx                     # rbx = level start
    mov r15d, 1                      # r15 = level end
    mov ebp, DEPTH                   # levels left
level:
    test ebp, ebp
    jz  bfs_done
    mov r9, rbx                      # r9 = index in level
expand:
    cmp r9, r15
    jae level_end
    lea r10, [rip + buttons]
    mov r11, r12                     # buttons left
press:
    test r11, r11
    jz  next_val
    mov rax, [r13 + r9 * 8]
    call apply                       # rax = new value
    # already seen?
    xor ecx, ecx
2:  cmp rcx, r14
    jae add_val
    cmp [r13 + rcx * 8], rax
    je  next_btn
    inc rcx
    jmp 2b
add_val:
    cmp r14, MAXVALS
    jae next_btn
    mov [r13 + r14 * 8], rax
    inc r14
next_btn:
    add r10, 32
    dec r11
    jmp press
next_val:
    inc r9
    jmp expand
level_end:
    mov rbx, r15
    mov r15, r14
    dec ebp
    jmp level
bfs_done:
    xor r15d, r15d                   # sum
    xor ecx, ecx
3:  cmp rcx, r14
    jae print
    add r15, [r13 + rcx * 8]
    inc rcx
    jmp 3b

print:
    # ---- print r15 in decimal ----
    mov rax, r15
    lea rsi, [rip + outbuf + 31]
    mov byte ptr [rsi], 10           # '\n'
    mov ecx, 10
3:  xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz 3b
    lea rdx, [rip + outbuf + 32]
    sub rdx, rsi                     # length
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# read_num: parse decimal digits at rsi (advancing it).
# Out: rax = value, rdx = 10^digits, rcx = digit count. Clobbers r10.
read_num:
    xor eax, eax
    mov edx, 1
    xor ecx, ecx
1:  movzx r10d, byte ptr [rsi]
    sub r10d, '0'
    cmp r10d, 9
    ja  2f
    imul rax, rax, 10
    add rax, r10
    imul rdx, rdx, 10
    inc rcx
    inc rsi
    jmp 1b
2:  ret

# apply: rax = value, r10 = button. Out: rax = new value.
# Clobbers rcx, rdx, rsi, rdi, r8.
apply:
    mov rcx, [r10]
    cmp rcx, B_APPEND
    je  a_append
    cmp rcx, B_MUL
    je  a_mul
    cmp rcx, B_DIV
    je  a_div
    cmp rcx, B_REPL
    je  a_repl
    cmp rcx, B_OCT
    je  a_oct
    # B_BKSP
    xor edx, edx
    mov ecx, 10
    div rcx
    ret
a_append:
    test rax, rax
    jz  1f
    imul rax, [r10 + 16]
    add rax, [r10 + 8]
    ret
1:  mov rax, [r10 + 8]
    ret
a_mul:
    imul rax, [r10 + 8]
    ret
a_div:
    xor edx, edx
    div qword ptr [r10 + 8]
    ret
a_repl:
    # walk digits from the right; rsi = result, rdi = place value
    xor esi, esi
    mov edi, 1
    mov r8d, 10
1:  xor edx, edx
    div r8                           # rax = rest, rdx = digit
    cmp rdx, [r10 + 8]
    jne 2f
    mov rdx, [r10 + 16]
    imul rdx, rdi
    add rsi, rdx
    imul rdi, [r10 + 24]
    jmp 3f
2:  imul rdx, rdi
    add rsi, rdx
    imul rdi, rdi, 10
3:  test rax, rax
    jnz 1b
    mov rax, rsi
    ret
a_oct:
    xor esi, esi
    mov edi, 1
1:  mov rdx, rax
    and edx, 7
    shr rax, 3
    imul rdx, rdi
    add rsi, rdx
    imul rdi, rdi, 10
    test rax, rax
    jnz 1b
    mov rax, rsi
    ret

usage:
    lea rsi, [rip + msg_usage]
    mov edx, msg_usage_len
    jmp die
open_failed:
    lea rsi, [rip + msg_open]
    mov edx, msg_open_len
    jmp die
parse_error:
    lea rsi, [rip + msg_parse]
    mov edx, msg_parse_len
die:
    mov eax, SYS_WRITE
    mov edi, 2
    syscall
    mov edi, 1
exit:
    mov eax, SYS_EXIT
    syscall
