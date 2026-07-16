##../writing-a-c-compiler-tests/tests/chapter_9/valid/no_arguments/variable_shadows_function.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    call _foo
    movl %eax, -4(%rbp)
    movl -4(%rbp), %r10d
    movl %r10d, -8(%rbp)
    cmpl $0, -8(%rbp)
    movl $0, -12(%rbp)
    setg -12(%rbp)
    movl -12(%rbp), %r10d
    movl %r10d, -16(%rbp)
    cmpl $0, -16(%rbp)
    je .Lfalse_Label_1
    movl $3, -20(%rbp)
    movl -8(%rbp), %r10d
    movl %r10d, -24(%rbp)
    movl -20(%rbp), %r10d
    addl %r10d, -24(%rbp)
    movl -24(%rbp), %r10d
    movl %r10d, -8(%rbp)
    jmp .Lfalse_Label_1
.Lfalse_Label_1:
    movl -8(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
.globl _foo
_foo:
    pushq %rbp
    movq %rsp, %rbp
    subq $0, %rsp
    movl $4, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
