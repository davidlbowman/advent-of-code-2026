# Advent of Code 2026 - Day 7, Part 1
# x86-64 Linux, raw syscalls, no libc.
# Locations are defined absolutely, as an offset from another location, or as
# the midpoint of two others (some more than once, some never resolvable).
# Propagate known positions to a fixpoint, then print SHOVEL as "x,y".

.intel_syntax noprefix
.globl _start

.equ SYS_READ,  0
.equ SYS_WRITE, 1
.equ SYS_OPEN,  2
.equ SYS_CLOSE, 3
.equ SYS_EXIT,  60

.equ BUFSZ, 1 << 20          # max input size
.equ MAXN,  1 << 14          # max distinct names
.equ MAXR,  1 << 14          # max rules (lines)
.equ RSZ,   48               # rule record size

# rule record: +0 type (0 at, 1 from, 2 between), +8 target, +16 a, +24 b,
#              +32 x / dx, +40 y / dy
.equ T_AT,   0
.equ T_FROM, 1
.equ T_BTW,  2

.equ SHOVEL, 0x53484F56454C  # "SHOVEL" packed one byte per letter

.section .bss
.lcomm buf,    BUFSZ
.lcomm names,  MAXN * 8      # packed names, index = location id
.lcomm rules,  MAXR * RSZ
.lcomm known,  MAXN
.lcomm px,     MAXN * 8
.lcomm py,     MAXN * 8
.lcomm outbuf, 64

.section .rodata
msg_usage: .ascii "usage: part1 <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: too many names or rules\n"
.equ msg_big_len, . - msg_big
msg_none:  .ascii "error: SHOVEL cannot be located\n"
.equ msg_none_len, . - msg_none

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
    mov rdx, BUFSZ - 1               # keep a zero byte after the data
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

    # ---- parse lines into rule records ----
    lea rsi, [rip + buf]
    lea r8,  [rsi + rbp]             # end of data
    lea r12, [rip + rules]
    xor r13d, r13d                   # rule count
    lea r14, [rip + names]
    xor r15d, r15d                   # name count
    mov rbx, r12                     # current rule
line_loop:
    cmp rsi, r8
    jae solve
    movzx eax, byte ptr [rsi]
    sub eax, 'A'
    cmp eax, 25
    jbe line_start
    inc rsi                          # newline or stray byte
    jmp line_loop
line_start:
    cmp r13, MAXR
    jae too_big
    call read_name
    call intern
    mov [rbx + 8], rax               # target
    add rsi, 4                       # " is "
    movzx eax, byte ptr [rsi]
    cmp al, 'a'
    je  rule_at
    cmp al, 'b'
    je  rule_btw
    # "<dx>,<dy> from NAME"
    call parse_int
    mov [rbx + 32], rax
    inc rsi                          # ','
    call parse_int
    mov [rbx + 40], rax
    add rsi, 6                       # " from "
    call read_name
    call intern
    mov [rbx + 16], rax
    mov qword ptr [rbx], T_FROM
    jmp rule_done
rule_at:
    add rsi, 3                       # "at "
    call parse_int
    mov [rbx + 32], rax
    inc rsi                          # ','
    call parse_int
    mov [rbx + 40], rax
    mov qword ptr [rbx], T_AT
    jmp rule_done
rule_btw:
    add rsi, 8                       # "between "
    call read_name
    call intern
    mov [rbx + 16], rax
    add rsi, 5                       # " and "
    call read_name
    call intern
    mov [rbx + 24], rax
    mov qword ptr [rbx], T_BTW
rule_done:
    add rbx, RSZ
    inc r13
    jmp line_loop

    # ---- propagate until nothing changes ----
solve:
    lea r9,  [rip + known]
    lea r10, [rip + px]
    lea r11, [rip + py]
fix_pass:
    xor ebp, ebp                     # changed flag
    mov rbx, r12
    xor ecx, ecx
rule_loop:
    cmp rcx, r13
    jae pass_done
    mov rdi, [rbx + 8]               # target
    cmp byte ptr [r9 + rdi], 0
    jne rule_next                    # already placed
    mov rax, [rbx]
    cmp rax, T_FROM
    je  do_from
    ja  do_btw
    mov rax, [rbx + 32]
    mov rdx, [rbx + 40]
    jmp place
do_from:
    mov rsi, [rbx + 16]
    cmp byte ptr [r9 + rsi], 0
    je  rule_next
    mov rax, [r10 + rsi * 8]
    add rax, [rbx + 32]
    mov rdx, [r11 + rsi * 8]
    add rdx, [rbx + 40]
    jmp place
do_btw:
    mov rsi, [rbx + 16]
    cmp byte ptr [r9 + rsi], 0
    je  rule_next
    mov r8, [rbx + 24]
    cmp byte ptr [r9 + r8], 0
    je  rule_next
    mov rax, [r10 + rsi * 8]
    add rax, [r10 + r8 * 8]
    sar rax, 1
    mov rdx, [r11 + rsi * 8]
    add rdx, [r11 + r8 * 8]
    sar rdx, 1
place:
    mov [r10 + rdi * 8], rax
    mov [r11 + rdi * 8], rdx
    mov byte ptr [r9 + rdi], 1
    mov ebp, 1
rule_next:
    add rbx, RSZ
    inc rcx
    jmp rule_loop
pass_done:
    test ebp, ebp
    jnz fix_pass

    # ---- look up SHOVEL ----
    mov rax, SHOVEL
    call intern
    cmp byte ptr [r9 + rax], 0
    je  no_shovel
    mov rbx, rax

    # ---- print "x,y\n" ----
    lea rdi, [rip + outbuf + 64]
    dec rdi
    mov byte ptr [rdi], 10
    mov rax, [r11 + rbx * 8]
    call put_signed
    dec rdi
    mov byte ptr [rdi], ','
    mov rax, [r10 + rbx * 8]
    call put_signed
    mov rsi, rdi
    lea rdx, [rip + outbuf + 64]
    sub rdx, rsi                     # length
    mov eax, SYS_WRITE
    mov edi, 1
    syscall

    xor edi, edi
    jmp exit

# read_name: rsi -> capital letters packed into rax (one byte each); advances rsi
read_name:
    xor eax, eax
1:  movzx edx, byte ptr [rsi]
    lea ecx, [rdx - 'A']
    cmp ecx, 25
    ja  2f
    shl rax, 8
    or  rax, rdx
    inc rsi
    jmp 1b
2:  ret

# intern: packed name in rax -> location id in rax (adds it if new)
intern:
    xor ecx, ecx
1:  cmp rcx, r15
    jae 2f
    cmp [r14 + rcx * 8], rax
    je  3f
    inc rcx
    jmp 1b
2:  cmp r15, MAXN
    jae too_big
    mov [r14 + r15 * 8], rax
    inc r15
3:  mov rax, rcx
    ret

# parse_int: optional sign then digits at rsi -> rax; advances rsi
parse_int:
    xor eax, eax
    xor ecx, ecx                     # 1 if negative
    movzx edx, byte ptr [rsi]
    cmp dl, '-'
    jne 1f
    mov ecx, 1
    inc rsi
    jmp 2f
1:  cmp dl, '+'
    jne 2f
    inc rsi
2:  movzx edx, byte ptr [rsi]
    sub edx, '0'
    cmp edx, 9
    ja  3f
    imul rax, rax, 10
    add rax, rdx
    inc rsi
    jmp 2b
3:  test ecx, ecx
    jz  4f
    neg rax
4:  ret

# put_signed: write rax in decimal just before rdi; rdi -> first byte written
put_signed:
    mov r8, rax
    test rax, rax
    jns 1f
    neg rax
1:  mov ecx, 10
2:  xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz 2b
    test r8, r8
    jns 3f
    dec rdi
    mov byte ptr [rdi], '-'
3:  ret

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
no_shovel:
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
