# Shared start-up, input, output and error code for every day.
#
#   BEGIN          entry point: reads argv[1] into buf, leaves rsi = buf, rbp = length
#   jmp print_u64  print rax and exit
#   jmp print_i64  print signed rax and exit
#   jmp print_xy   print "rax,rdx" (signed) and exit
#   jmp print_buf  print rdx bytes at rsi and exit
#   jmp too_big / bad_input    report and exit 1
#
# Touching a fresh page costs far more than the arithmetic most days need, so
# tables are kept small and packed together. Baseline is x86-64-v3 (AVX2, BMI2).
# Each day is one file; --defsym PART=1 or PART=2 picks the program to build.
# Add --defsym TIMING=1 to print TSC ticks from entry to answer instead.

.ifndef PART
.error "choose a part with --defsym PART=1 or PART=2"
.endif

.intel_syntax noprefix
.globl _start

.equ BUFSZ, 1 << 20

.bss
.balign 4096
        .skip 128                    # writable room before the input
buf:    .skip BUFSZ + 128            # zeroed room after it

.section .rodata
msg_usage: .ascii "usage: <program> <input-file>\n"
.equ msg_usage_len, . - msg_usage
msg_open:  .ascii "error: cannot open input\n"
.equ msg_open_len, . - msg_open
msg_big:   .ascii "error: input too large\n"
.equ msg_big_len, . - msg_big
msg_bad:   .ascii "error: bad input\n"
.equ msg_bad_len, . - msg_bad

.text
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
bad_input:
    lea rsi, [rip + msg_bad]
    mov edx, msg_bad_len
die:
    mov eax, 1
    mov edi, 2
    syscall
    mov edi, 1
    mov eax, 60
    syscall

.ifdef TIMING
ticks:
    lfence
    rdtsc
    shl rdx, 32
    or  rax, rdx
    sub rax, [rip + buf - 128]
    lea rsi, [rsp - 9]
    mov byte ptr [rsi], 10
    sub rsp, 128
    call put_dec
    add rsp, 128
    jmp flush
.endif

# rax -> decimal digits ending just before rsi; rsi moves back to the first one.
# clobbers rax, rcx, rdx, rdi
put_dec:
    mov rdi, 0xCCCCCCCCCCCCCCCD
1:  mov rcx, rax
    mul rdi
    shr rdx, 3                       # quotient by 10
    lea rax, [rdx + rdx * 4]
    add rax, rax
    sub rcx, rax
    add cl, '0'
    dec rsi
    mov [rsi], cl
    mov rax, rdx
    test rdx, rdx
    jnz 1b
    ret

put_signed:
    test rax, rax
    jns put_dec
    neg rax
    call put_dec
    dec rsi
    mov byte ptr [rsi], '-'
    ret

print_xy:
.ifdef TIMING
    jmp ticks
.endif
    mov rbx, rax
    mov rax, rdx
    lea rsi, [rsp - 9]
    mov byte ptr [rsi], 10
    sub rsp, 128
    call put_signed
    dec rsi
    mov byte ptr [rsi], ','
    mov rax, rbx
    call put_signed
    add rsp, 128
    jmp flush

print_i64:
.ifdef TIMING
    jmp ticks
.endif
    lea rsi, [rsp - 9]
    mov byte ptr [rsi], 10
    sub rsp, 128
    call put_signed
    add rsp, 128
    jmp flush

print_u64:
.ifdef TIMING
    jmp ticks
.endif
    lea rsi, [rsp - 9]
    mov byte ptr [rsi], 10
    sub rsp, 128
    call put_dec
    add rsp, 128
flush:                               # write [rsi, rsp - 8)
    lea rdx, [rsp - 8]
    sub rdx, rsi
    jmp write_out
print_buf:
.ifdef TIMING
    jmp ticks
.endif
write_out:
    mov eax, 1
    mov edi, 1
    syscall
    xor edi, edi
    mov eax, 60
    syscall

.macro BEGIN
.text
.balign 64
_start:
.ifdef TIMING
    rdtsc
    shl rdx, 32
    or  rax, rdx
    mov r15, rax
.endif
    cmp dword ptr [rsp], 2           # argc
    jb  usage
    mov rdi, [rsp + 16]              # argv[1]
    mov eax, 2                       # open(path, O_RDONLY)
    xor esi, esi
    syscall
    test eax, eax
    js  open_failed
    mov edi, eax
    xor ebp, ebp
1:  mov edx, BUFSZ                   # read until end of file
    sub edx, ebp
    jz  too_big
    lea rsi, [rip + buf]
    add rsi, rbp
    xor eax, eax
    syscall
    add rbp, rax
    test rax, rax
    jg  1b
    js  open_failed
    lea rsi, [rip + buf]
.ifdef TIMING
    mov [rsi - 128], r15
.endif
.endm
