##../writing-a-c-compiler-tests/tests/chapter_9/valid/libraries/no_function_calls/division.c
.globl _f
_f:
    pushq %rbp
    movq %rsp, %rbp
    subq $96, %rsp
    movl %edi, -4(%rbp)
    movl %esi, -8(%rbp)
    movl %edx, -12(%rbp)
    movl %ecx, -16(%rbp)
    movl -4(%rbp), %eax
    cdq
    idivl -8(%rbp)
    movl %eax, -20(%rbp)
    movl -20(%rbp), %r10d
    movl %r10d, -24(%rbp)
    cmpl $10, -4(%rbp)
    movl $0, -28(%rbp)
    sete -28(%rbp)
    movl -28(%rbp), %r10d
    movl %r10d, -32(%rbp)
    cmpl $0, -32(%rbp)
    je .Lfalse_Label_1
    cmpl $2, -8(%rbp)
    movl $0, -36(%rbp)
    sete -36(%rbp)
    movl -36(%rbp), %r10d
    movl %r10d, -40(%rbp)
    cmpl $0, -40(%rbp)
    je .Lfalse_Label_1
    movl $1, -44(%rbp)
    jmp .Lend_Label_2
.Lfalse_Label_1:
    movl $0, -44(%rbp)
.Lend_Label_2:
    movl -44(%rbp), %r10d
    movl %r10d, -48(%rbp)
    cmpl $0, -48(%rbp)
    je .Lfalse_Label_3
    cmpl $100, -12(%rbp)
    movl $0, -52(%rbp)
    sete -52(%rbp)
    movl -52(%rbp), %r10d
    movl %r10d, -56(%rbp)
    cmpl $0, -56(%rbp)
    je .Lfalse_Label_3
    movl $1, -60(%rbp)
    jmp .Lend_Label_4
.Lfalse_Label_3:
    movl $0, -60(%rbp)
.Lend_Label_4:
    movl -60(%rbp), %r10d
    movl %r10d, -64(%rbp)
    cmpl $0, -64(%rbp)
    je .Lfalse_Label_5
    cmpl $4, -16(%rbp)
    movl $0, -68(%rbp)
    sete -68(%rbp)
    movl -68(%rbp), %r10d
    movl %r10d, -72(%rbp)
    cmpl $0, -72(%rbp)
    je .Lfalse_Label_5
    movl $1, -76(%rbp)
    jmp .Lend_Label_6
.Lfalse_Label_5:
    movl $0, -76(%rbp)
.Lend_Label_6:
    movl -76(%rbp), %r10d
    movl %r10d, -80(%rbp)
    cmpl $0, -80(%rbp)
    je .Lfalse_Label_7
    cmpl $5, -24(%rbp)
    movl $0, -84(%rbp)
    sete -84(%rbp)
    movl -84(%rbp), %r10d
    movl %r10d, -88(%rbp)
    cmpl $0, -88(%rbp)
    je .Lfalse_Label_7
    movl $1, -92(%rbp)
    jmp .Lend_Label_8
.Lfalse_Label_7:
    movl $0, -92(%rbp)
.Lend_Label_8:
    movl -92(%rbp), %r10d
    movl %r10d, -96(%rbp)
    cmpl $0, -96(%rbp)
    je .Lfalse_Label_9
    movl $1, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    jmp .Lfalse_Label_9
.Lfalse_Label_9:
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
