R type: 0x00
I type: 0x01
J type: 0x10
NOP/HALT: 0x11

# R type: 
6 bits remaining opcode; 7 bits funct
* ADD, SUB, AND, OR, XOR, NOR, NOT, SLL, SRL, SRA, SLLV, SRLV, SRAV, CMP, 
* MUL, MAC, MULV, MACV,
* CMOVZ, CMOVN, CMOVG, CMOVL, 
* JR, 
* ADDV, SUBV, ANDV, ORV, XORV, NORV, SPLAT,
* REDS, REDA, REDO, REDX, REDN

opcode: 8 bits
opcode[7:6] = 0b00
opcode[5:3] = src of write back MUX / functional unit:
            * 0b000 => Vector instruction
            * 0b001 => Conditional move type instruction
            * 0b010 => ALU type instruction
            * 0b011 => Data memory instruction
            * 0b100 => PC type instruction
            * 0b101 => Multiplier family (MUL / MAC / MULV / MACV)
            * 0b110 => currently unallocated
            * 0b111 => currently unallocated

## Vector instruction
opcode[2]   = reduction 
        
### Vector -> Vector instruction
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:4]  = logic_func
funct[3]    = splat_src
* ADDV      : 0b00 000 0 10 (vs, vt, vd) 0 00 0 000     ; vd = { vs[0..] + vt[0..]  }
* SUBV      : 0b00 000 0 10 (vs, vt, vd) 1 00 0 000     ; vd = { vs[0..] - vt[0..]  }
* ANDV      : 0b00 000 0 11 (vs, vt, vd) 0 00 0 000     ; vd = { vs[0..] & vt[0..]  }
* ORV       : 0b00 000 0 11 (vs, vt, vd) 0 01 0 000     ; vd = { vs[0..] | vt[0..]  }
* XORV      : 0b00 000 0 11 (vs, vt, vd) 0 10 0 000     ; vd = { vs[0..] ^ vt[0..]  }
* NORV      : 0b00 000 0 11 (vs, vt, vd) 0 11 0 000     ; vd = { ~(vs[0..] | vt[0..]) }
* SPLAT     : 0b00 000 0 00 (rs, xx, vd) 0 00 1 000     ; vd = {rs, rs, rs, rs}

### Vector -> Scalar instruction
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:4]  = logic_func
funct[3]    = splat_src
* REDS      : 0b00 000 1 10 (vs, xx, rd) 0 00 0 000     ; rd = +(vs)
* REDA      : 0b00 000 1 11 (vs, xx, rd) 0 00 0 000     ; rd = &(vs)
* REDO      : 0b00 000 1 11 (vs, xx, rd) 0 01 0 000     ; rd = |(vs)
* REDX      : 0b00 000 1 11 (vs, xx, rd) 0 10 0 000     ; rd = ^(vs)
* REDN      : 0b00 000 1 11 (vs, xx, rd) 0 11 0 000     ; rd = ~|(vs)


## Conditional Move type instruction
funct[6]    = zero
funct[5]    = non_zero
funct[4]    = greater
funct[3]    = lesser_equal
* CMOVZ     : 0b00 001 000 (rs, xx, rd) 1 0 0 0 000     ; if zero flag                      : rd = rs
* CMOVN     : 0b00 001 000 (rs, xx, rd) 0 1 0 0 000     ; if not zero flag                  : rd = rs 
* CMOVG     : 0b00 001 000 (rs, xx, rd) 0 0 1 0 000     ; if not zero flag && not sign flag : rd = rs
* CMOVL     : 0b00 001 000 (rs, xx, rd) 0 0 0 1 000     ; if zero flag || sign flag         : rd = rs


## For ALU type instruction
### NOTE: All ALU instruction set up zero and sign flag
opcode[2]   = reg_write
opcode[1:0] = func_class
funct[6]    = add_bar_sub
funct[5:3]  = logic_func
funct[2]    = shift_src
funct[1:0]  = shift_func

* ADD       : 0b00 010 1 10 (rs, rt, rd) 0 000 0 00     ; rd = rs + rt
* SUB       : 0b00 010 1 10 (rs, rt, rd) 1 000 0 00     ; rd = rs - rt
* AND       : 0b00 010 1 11 (rs, rt, rd) 0 000 0 00     ; rd = rs & rt
* OR        : 0b00 010 1 11 (rs, rt, rd) 0 001 0 00     ; rd = rs | rt
* XOR       : 0b00 010 1 11 (rs, rt, rd) 0 010 0 00     ; rd = rs ^ rt
* NOR       : 0b00 010 1 11 (rs, rt, rd) 0 011 0 00     ; rd = ~(rs | rt)
* NOT       : 0b00 010 1 11 (rs, xx, rd) 0 100 0 00     ; rd = ~rs
* SLL       : 0b00 010 1 01 (rs, xx, rd) 0 000 0 01     ; rd = rs << shamt
* SRL       : 0b00 010 1 01 (rs, rt, rd) 0 000 0 10     ; rd = rs >> shamt
* SRA       : 0b00 010 1 01 (rs, rt, rd) 0 000 0 11     ; rd = rs >> shamt      (preserving sign)
* SLLV      : 0b00 010 1 01 (rs, rt, rd) 0 000 1 01     ; rd = rs << rt[4:0]
* SRLV      : 0b00 010 1 01 (rs, rt, rd) 0 000 1 10     ; rd = rs >> rt[4:0]
* SRAV      : 0b00 010 1 01 (rs, rt, rd) 0 000 1 11     ; rd = rs >> rt[4:0]    (preserving sign)
* CMP       : 0b00 010 0 10 (rs, rt, rd) 1 000 0 00     ; rs - rt 

## PC type instruction
funct[6]    = branch
funct[5:4]  = br_type
funct[3:2]  = pc_src
* JR        : 0b00 100 000 (rs, rt, rd) 0 00 10 00      ; pc = jr

## Multiplier family instructions (MUL, MAC, MULV, MACV)
opcode[7:6] = 0b00 (R-type)
opcode[5:3] = 0b101 (MUL unit)
opcode[2]   = vector_bar_scalar (0: Scalar, 1: Vector)
opcode[1]   = 0 (reserved)
opcode[0]   = mac_bar_mul (0: MUL, 1: MAC)

* MUL       : 0b00 101 0 0 0 (rs, rt, rd) 0000000       ; rd = rs * rt    
* MAC       : 0b00 101 0 0 1 (rs, rt, rd) 0000000       ; rd = rd + rs * rt
* MULV      : 0b00 101 1 0 0 (vs, vt, vd) 0000000       ; vd = { vs[0..] * vt[0..] }
* MACV      : 0b00 101 1 0 1 (vs, vt, vd) 0000000       ; vd = { vd[0..] + (vs[0..] * vt[0..])}

# I type:
6 bits opcode remaining
* SPLATI,
* ADDI, ANDI, ORI, XORI, NORI, LUI, DECJ,
* LB, SB, LW, SW, LV, SV, LBI, SBI, LWI, SWI,

opcode: 8bits
opcode[7:6] = 0b01
opcode[5:4] : last two bits of write back used
            * 0b00 => vector instruction
            * 0b10 => ALU instruction
            * 0b11 => Data type instruction

## Vector instruction
opcode[2]   = splat_src
opcode[1:0] = func_class
* SPLATI    : 0b01 00 0000 (xx, vt) imm                 ; vt = { imm, imm, imm, imm }

## ALU instructions
### NOTE: The ALU instructions set up the zero and sign flag
(opcode[3] 
& opcode[2])= add_bar_sub
opcode[3:2] = logic_func
opcode[1:0] = func_class
* ADDI      : 0b01 10 0010 (rs, rt) imm                 ; rt = rs + imm
* ANDI      : 0b01 10 0011 (rs, rt) imm                 ; rt = rs & imm
* ORI       : 0b01 10 0111 (rs, rt) imm                 ; rt = rs | imm
* XORI      : 0b01 10 1011 (rs, rt) imm                 ; rt = rs ^ imm
* NORI      : 0b01 10 1111 (rs, rt) imm                 ; rt = ~(rs | imm)
* LUI       : 0b01 10 0000 (xx, rt) imm                 ; rt = imm << 16
* DECJ      : 0b01 10 1110 (rs, xx) imm                 ; rs = rs - 1; if (rs == 0) jump

## Data type instructions
### NOTE: If the rs register is not aligned properly, it will lead to memory corruption as the last few bits are chopped off to calculate address
opcode[3]   = whether to increment
opcode[2]   = store_bar_load
opcode[1:0] = type of load/store
            * 0b00 => byte
            * 0b01 => word
            * 0b10 => vector

* LB        : 0b01 11 0 1 00 (rs, rt) imm               ; rt = imm(rs) // Single Byte 
* SB        : 0b01 11 0 0 00 (rs, rt) imm               ; imm(rs) = rt // Single Bytes
* LW        : 0b01 11 0 1 01 (rs, rt) imm               ; rt = imm(rs) // 4 Bytes
* SW        : 0b01 11 0 0 01 (rs, rt) imm               ; imm(rs) = rt // 4 Byte
* LV        : 0b01 11 0 1 10 (rs, rt) imm               ; rt = imm(rs) // 16 Bytes
* SV        : 0b01 11 0 0 10 (rs, rt) imm               ; imm(rs) = rs // 16 Bytes
* LBI       : 0b01 11 1 1 00 (rs, rt) imm               ; rt = imm(rs); rs = rs + 1 // Single Byte
* SBI       : 0b01 11 1 0 00 (rs, rt) imm               ; imm(rs) = rt; rs = rs + 1 // Single Byte
* LWI       : 0b01 11 1 1 01 (rs, rt) imm               ; rt = imm(rs); rs = rs + 4 // 4 Bytes
* SWI       : 0b01 11 1 0 01 (rs, rt) imm               ; imm(rs) = rt; rs = rs + 4 // 4 Bytes

# J type:
6 opcode bits remaining
* J, JAL, 
* BZ, BN, BG, BL,

opcode[7:6] = 0b10
opcode[5]   = unconditional_bar_conditional
opcode[4]   = branch
opcode[3:2] = br_type
opcode[1:0] = pc_src

* J         : 0b10 0 0 00 01 jta                        ; pc = {(pc[31:2] + 1)[29:24], jta[24:0], 2'b00}
* JAL       : 0b10 0 1 00 01 jta                        ; pc = {(pc[31:2] + 1)[29:24], jta[24:0], 2'b00}
* BZ        : 0b10 1 0 00 00 00000000 imm               ; if zero                   : pc = pc[31:2] + 1 + imm
* BN        : 0b10 1 0 01 00 00000000 imm               ; if not zero               : pc = pc[31:2] + 1 + imm
* BG        : 0b10 1 0 10 00 00000000 imm               ; if not zero && not sign   : pc = pc[31:2] + 1 + imm
* BL        : 0b10 1 0 11 00 00000000 imm               ; if zero || sign           : pc = pc[31:2] + 1 + imm

# NOP/HALT:
* NOP       : 0b110 (29 0)                              ; Does Nothing
* HALT      : 0b111 (29 0)                              ; Halts execution of processor
