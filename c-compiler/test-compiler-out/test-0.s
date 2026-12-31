##../writing-a-c-compiler-tests/tests/chapter_10/valid/static_local_multiple_scopes.c
.globl _print_letters
    .text
_print_letters:
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    movl _i.2(%rip), %edi
    call _putchar
    movl %eax, -4(%rbp)
    movl _i.2(%rip), %r10d
    movl %r10d, -8(%rbp)
    addl $1, -8(%rbp)
    movl -8(%rbp), %r10d
    movl %r10d, _i.2(%rip)
    movl _i.3(%rip), %edi
    call _putchar
    movl %eax, -12(%rbp)
    movl _i.3(%rip), %r10d
    movl %r10d, -16(%rbp)
    addl $1, -16(%rbp)
    movl -16(%rbp), %r10d
    movl %r10d, _i.3(%rip)
    movl $10, %edi
    call _putchar
    movl %eax, -20(%rbp)
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
.globl _main
    .text
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    movl $0, -4(%rbp)
.Lstart.for.5:
    cmpl $26, -4(%rbp)
    movl $0, -8(%rbp)
    setl -8(%rbp)
    cmpl $0, -8(%rbp)
    je .Lbreak.for.5
    call _print_letters
    movl %eax, -12(%rbp)
.Lcontinue.for.5:
    movl -4(%rbp), %r10d
    movl %r10d, -16(%rbp)
    addl $1, -16(%rbp)
    movl -16(%rbp), %r10d
    movl %r10d, -4(%rbp)
    jmp .Lstart.for.5
.Lbreak.for.5:
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    .data
    .balign 4
_i.3:
    .long 97
    .data
    .balign 4
_i.2:
    .long 65
