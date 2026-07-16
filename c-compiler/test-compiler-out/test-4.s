##../writing-a-c-compiler-tests/tests/chapter_9/valid/no_arguments/function_shadows_variable.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    movl $3, -4(%rbp)
    movl $4, -8(%rbp)
    movl -4(%rbp), %r10d
    movl %r10d, -12(%rbp)
    movl -8(%rbp), %r10d
    addl %r10d, -12(%rbp)
    cmpl $0, -12(%rbp)
    movl $0, -16(%rbp)
    setg -16(%rbp)
    movl -16(%rbp), %r10d
    movl %r10d, -20(%rbp)
    cmpl $0, -20(%rbp)
    je .Lfalse_Label_1
    call _foo
    movl %eax, -24(%rbp)
    movl -24(%rbp), %r10d
    movl %r10d, -8(%rbp)
    jmp .Lfalse_Label_1
.Lfalse_Label_1:
    movl -4(%rbp), %r10d
    movl %r10d, -28(%rbp)
    movl -8(%rbp), %r10d
    addl %r10d, -28(%rbp)
    movl -28(%rbp), %eax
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
    movl $8, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
