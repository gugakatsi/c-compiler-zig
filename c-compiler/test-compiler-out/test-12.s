##../writing-a-c-compiler-tests/tests/chapter_3/valid/add.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $4, %rsp
    movl $1, -4(%rbp)
    addl $2, -4(%rbp)
    movl -4(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
