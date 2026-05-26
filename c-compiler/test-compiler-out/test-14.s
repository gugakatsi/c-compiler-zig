##../writing-a-c-compiler-tests/tests/chapter_3/valid/unop_parens.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $8, %rsp
    movl $1, -4(%rbp)
    addl $1, -4(%rbp)
    movl -4(%rbp), %r10d
    movl %r10d, -8(%rbp)
    notl -8(%rbp)
    movl -8(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
