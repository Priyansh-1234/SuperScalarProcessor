# Instruction Formats and Opcode Allocation
***
This document goes over the types of instructions, their encoding,
all the instructions and their opcode / funct allocations.


## Types of instructions supported
***
4 types:
* R type
* I type
* J type
* Special type

## Instruction encoding
***
The instructions are of a standard 32 bit length

* R type: 
    - Uses all 3 registers
    - Alu type instruction 
       * rd <- rs op rt 
    - 8 bit opcode | 4 bit rs | 4 bit rt | 4bit rd | 5 bit shamt | 7 bit funct
* I type: 
    - Last 16 bits used as an immediate value
    - Alu type instructions
       * rt <- rs op imm (For ALU type instruction)
    - Memory type instructions:
       * Mem[rs + imm] <- rt
       * rt <- Mem[rs + imm]
    - Jump type instructions
        * pc <- pc + 4 + imm
    - 8 bit opcode | 4 bit rs | 4 bit rt | 16 bit immediate
* J type:
    - Last 24 bits used as a jump target address
    - 8 bit opcode | 24 bit jta
* Special type:
    - Two instructions
        * `nop`
        * `halt`

## Opcode Allocation
***

## R type
opcode[7:6] = 2'b00
opcode[5:3] = write_back_src
* 3'b000 => MUL
* 3'b001 => Vector Instruction
* 3'b010 => ALU type
* 3'b011 => Data Memory
* 3'b100 => JR
* 3'b101 => Reduction
* 3'b110 => CMOV
* 3'b111 => Unused

### MUL
opcode[2] = vector_bar_scalar
opcode[1] = 0
opcode[0] = mul_bar_mac

* mul           : 00 000 100 (rs, rt, rd) 0000000               ; `rd <- rs * rt`
* mac           : 00 000 101 (rs, rt, rd) 0000000               ; `rd <- rd + rs * rt`
* mulv          : 00 000 000 (vs, vt, vd) 0000000               ; `vd <- vs * vt`
* macv          : 00 000 001 (vs, vt, vd) 0000000               ; `vd <- vd + vs * vt`

### Vector Instructions
opcode[2]   = splat_src
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:3]  = logic_func
funct[2]    = reduction

* splat         : 00 001 1 00 (rs, xx, vd) 0 000 000            ; `vd <- splat(rs)`
* addv          : 00 001 0 10 (vs, vt, vd) 0 000 000            ; `vd <- vs + vt`
* subv          : 00 001 0 10 (vs, vt, vd) 1 000 000            ; `vd <- vs + vt`
* andv          : 00 001 0 11 (vs, vt, vd) 0 000 000            ; `vd <- vs & vt`
* orv           : 00 001 0 11 (vs, vt, vd) 0 001 000            ; `vd <- vs | vt`
* xorv          : 00 001 0 11 (vs, vt, vd) 0 010 000            ; `vd <- vs ^ vt`
* norv          : 00 001 0 11 (vs, vt, vd) 0 011 000            ; `vd <- vs ~| vt`
* valign        : 00 001 0 01 (vs, vt, vd shamt) 0000000        ; `vd <- {vt, vs} >> (shamt * 32)`

### ALU type
opcode[2]   = rf32_write_en
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:3]  = logic_func
funct[2]    = shift_src
funct[1:0]  = shift_func

* sll           : 00 010 1 01 (rs, xx, rd, shamt) 0 000 0 01    ; `rd <- rs << shamt`
* srl           : 00 010 1 01 (rs, xx, rd, shamt) 0 000 0 10    ; `rd <- rs >> shamt`
* sra           : 00 010 1 01 (rs, xx, rd, shamt) 0 000 0 11    ; `rd <- rs >>> shamt`
* sllv          : 00 010 1 01 (rs, rt, rd) 0 000 1 01           ; `rd <- rs << rt[4:0]`
* srlv          : 00 010 1 01 (rs, rt, rd) 0 000 1 10           ; `rd <- rs >> rt[4:0]`
* srav          : 00 010 1 01 (rs, rt, rd) 0 000 1 11           ; `rd <- rs >>> rt[4:0]`
* add           : 00 010 1 10 (rs, rt, rd) 0 000 0 00           ; `rd <- rs + rt`
* sub           : 00 010 1 10 (rs, rt, rd) 1 000 0 00           ; `rd <- rs - rt`
* cmp           : 00 010 0 10 (rs, rt, xx) 1 000 0 00           ; `rs - rt`
* and           : 00 010 1 11 (rs, rt, rd) 0 000 0 00           ; `rd <- rs & rt`
* or            : 00 010 1 11 (rs, rt, rd) 0 001 0 00           ; `rd <- rs & rt`
* xor           : 00 010 1 11 (rs, rt, rd) 0 010 0 00           ; `rd <- rs & rt`
* nor           : 00 010 1 11 (rs, rt, rd) 0 011 0 00           ; `rd <- rs & rt`
* not           : 00 010 1 11 (rs, xx, rd) 0 100 0 00           ; `rd <- ~rs`

### Data Memory
No R type Data Memory instruction

### PC related
opcode[2]   = 0
opcode[1:0] = pc_src
* jr            : 00 100 0 10 (rs, xx, xx) 0000000              ; `pc <- rs`

### Reduction Instruction
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:3]  = func_class
funct[2]    = reduction

* reds          : 00 101 0 10 (vs, xx, rd) 0 000 1 00           ; `rd <- +(vs)`
* reda          : 00 101 0 11 (vs, xx, rd) 0 000 1 00           ; `rd <- &(vs)`
* redo          : 00 101 0 11 (vs, xx, rd) 0 001 1 00           ; `rd <- &(vs)`
* redx          : 00 101 0 11 (vs, xx, rd) 0 010 1 00           ; `rd <- &(vs)`
* redn is not an instruction as nor is not associative

### CMOV
opcode[2] = 0
opcode[1:0] = conditional move type
* cmovz         : 00 110 000 (rs, xx, rd) 0000000               ; `rd <- rs if (zero)`
* cmovn         : 00 110 001 (rs, xx, rd) 0000000               ; `rd <- rs if (!zero)`
* cmovg         : 00 110 010 (rs, xx, rd) 0000000               ; `rd <- rs if (!zero && !sign)`
* cmovl         : 00 110 011 (rs, xx, rd) 0000000               ; `rd <- rs if (zero || sign)`


## I type
***
opcode[7:6] = 2'b01
opcode[5:4] = write_back_src[1:0]
* 2'b01 => Vector instruction
* 2'b10 => ALU type
* 2'b11 => Data Memory type

### Vector type
opcode[2] = splat_src
opcode[1:0] = func_class
* splati        : 01 01 0 0 00 (xx, vt) imm                     ; `vt <- splat(imm)`

### ALU type
opcode[3:2]             = logic_func[1:0]
opcode[3] & opcode[2]   = add_bar_sub 
opcode[1:0]             = func_class

* lui           : 01 10 00 00 (xx, rt) imm                      ; `rt <- imm << 16`
* addi          : 01 10 00 10 (rs, rt) imm                      ; `rt <- rs + imm`
* andi          : 01 10 00 11 (rs, rt) imm                      ; `rt <- rs & imm`
* ori           : 01 10 01 11 (rs, rt) imm                      ; `rt <- rs | imm`
* xori          : 01 10 10 11 (rs, rt) imm                      ; `rt <- rs ^ imm`
* nori          : 01 10 11 11 (rs, rt) imm                      ; `rt <- rs ~| imm`
* decj          : 01 10 11 10 (rs, xx) imm                      ; `rs <- rs - 1; if (rs != 0) pc <- pc + 4 + imm`

### Data Memory type
opcode[3]   = increment
opcode[2]   = store_bar_load
opcode[1:0] = load_store_type

* lb            : 01 11 0 1 00 (rs, rt) imm                     ; `rt <- imm(rs); byte fetched`
* lbi           : 01 11 1 1 00 (rs, rt) imm                     ; `rt <- imm(rs); rs <- rs + 1`
* lw            : 01 11 0 1 01 (rs, rt) imm                     ; `rt <- imm(rs); word fetched`
* lwi           : 01 11 1 1 01 (rs, rt) imm                     ; `rt <- imm(rs); rs <- rs + 4`
* lv            : 01 11 0 1 10 (rs, vt) imm                     ; `vt <- imm(rs); vector fetched`
* lvi           : 01 11 1 1 10 (rs, vt) imm                     ; `vt <- imm(rs); rs <- rs + 16`
* sb            : 01 11 0 0 00 (rs, rt) imm                     ; `imm(rs) <- rt; byte written`
* sbi           : 01 11 1 0 00 (rs, rt) imm                     ; `imm(rs) <- rt; rs <- rs + 1`
* sw            : 01 11 0 0 01 (rs, rt) imm                     ; `imm(rs) <- rt; word written`
* swi           : 01 11 1 0 01 (rs, rt) imm                     ; `imm(rs) <- rt; rs <- rs + 4`
* sv            : 01 11 0 0 10 (rs, vt) imm                     ; `imm(rs) <- vt; vector written`
* svi           : 01 11 1 0 10 (rs, vt) imm                     ; `imm(rs) <- vt; rs <- rs + 16`

## J type
***
opcode[7:6] = 2'b10
opcode[5]   = unconditional_bar_conditional // branch
opcode[4]   = link
opcode[3:2] = br_type
opcode[1:0] = pc_src

### Unconditional Jumps
* j             : 10 0 0 00 01 jta                              ; `pc <- pc | jta`
* jal           : 10 0 1 00 01 jta                              ; `pc <- pc | jta; ra <- pc + 4`

### Conditional Jumps
* bz            : 10 1 0 00 00 jta                              ; `pc <- pc + 4 + imm if (zero)`
* bn            : 10 1 0 01 00 jta                              ; `pc <- pc + 4 + imm if (!zero)`
* bg            : 10 1 0 10 00 jta                              ; `pc <- pc + 4 + imm if (!zero && !sign)`
* bl            : 10 1 0 11 00 jta                              ; `pc <- pc + 4 + imm if (zero || sign)`

## Special type
***
opcode[7:6] = 2'b11
opcode[5]   = stop_fetching
* nop           : C0000000
* halt          : E0000000
