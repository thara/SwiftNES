extension CPUEmulator {
    func execute(_ nes: NES, _ instruction: CPUInstruction) {
        let addressingMode = instruction.addressingMode
        let operand = getOperand(nes, addressingMode)

        switch (instruction.mnemonic, instruction.addressingMode) {
        case (.LDA, _):  // loadAccumulator
            nes.cpu.A = read(nes, at: operand)
        case (.LDX, _):  // loadXRegister
            nes.cpu.X = read(nes, at: operand)
        case (.LDY, _):  // loadYRegister
            nes.cpu.Y = read(nes, at: operand)
        case (.STA, .indirectIndexed):  // storeAccumulator
            write(nes, nes.cpu.A, at: operand)
            tick(nes)
        case (.STA, _):  // storeAccumulator
            write(nes, nes.cpu.A, at: operand)
        case (.STX, _):  // storeXRegister
            write(nes, nes.cpu.X, at: operand)
        case (.STY, _):  // storeYRegister
            write(nes, nes.cpu.Y, at: operand)
        case (.TAX, _):  // transferAccumulatorToX
            nes.cpu.X = nes.cpu.A
            tick(nes)
        case (.TSX, _):  // transferStackPointerToX
            nes.cpu.X = nes.cpu.S
            tick(nes)
        case (.TAY, _):  // transferAccumulatorToY
            nes.cpu.Y = nes.cpu.A
            tick(nes)
        case (.TXA, _):  // transferXtoAccumulator
            nes.cpu.A = nes.cpu.X
            tick(nes)
        case (.TXS, _):  // transferXtoStackPointer
            nes.cpu.S = nes.cpu.X
            tick(nes)
        case (.TYA, _):  // transferYtoAccumulator
            nes.cpu.A = nes.cpu.Y
            tick(nes)
        case (.PHA, _):  // pushAccumulator
            pushStack(nes, nes.cpu.A)
            tick(nes)
        case (.PHP, _):  // pushProcessorStatus
            // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
            // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
            pushStack(nes, nes.cpu.P.rawValue | CPU.Status.operatedB.rawValue)
            tick(nes)
        case (.PLA, _):  // pullAccumulator
            nes.cpu.A = pullStack(nes)
            tick(nes, count: 2)
        case (.PLP, _):  // pullProcessorStatus
            // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
            // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
            nes.cpu.P = CPU.Status(rawValue: pullStack(nes) & ~CPU.Status.B.rawValue | CPU.Status.R.rawValue)
            tick(nes, count: 2)
        case (.AND, _):  // bitwise AND withAccumulator
            executeAND(nes, operand: operand)
        case (.EOR, _):  // bitwise Exclusive OR
            executeEOR(nes, operand: operand)
        case (.ORA, _):  // bitwise OR with Accumulator
            executeORA(nes, operand: operand)
        case (.BIT, _):  // testBits
            let value = read(nes, at: operand)
            let data = nes.cpu.A & value
            nes.cpu.P.remove([.Z, .V, .N])
            if data == 0 {
                nes.cpu.P.formUnion(.Z)
            } else {
                nes.cpu.P.remove(.Z)
            }
            if value[6] == 1 {
                nes.cpu.P.formUnion(.V)
            } else {
                nes.cpu.P.remove(.V)
            }
            if value[7] == 1 {
                nes.cpu.P.formUnion(.N)
            } else {
                nes.cpu.P.remove(.N)
            }
        case (.ADC, _):  // addWithCarry
            executeAOR(nes, operand: operand)
        case (.SBC, _):  // subtractWithCarry
            executeSBC(nes, operand: operand)
        case (.CMP, _):  // compareAccumulator
            executeCMP(nes, operand: operand)
        case (.CPX, _):  // compareXRegister
            let value = read(nes, at: operand)
            let cmp = nes.cpu.X &- value
            nes.cpu.P.remove([.C, .Z, .N])
            nes.cpu.P.setZN(cmp)
            if nes.cpu.X >= value {
                nes.cpu.P.formUnion(.C)
            } else {
                nes.cpu.P.remove(.C)
            }
        case (.CPY, _):  // compareYRegister
            let value = read(nes, at: operand)
            let cmp = nes.cpu.Y &- value

            nes.cpu.P.remove([.C, .Z, .N])
            nes.cpu.P.setZN(cmp)
            if nes.cpu.Y >= value {
                nes.cpu.P.formUnion(.C)
            } else {
                nes.cpu.P.remove(.C)
            }
        case (.INC, _):  // incrementMemory
            let result = read(nes, at: operand) &+ 1
            nes.cpu.P.setZN(result)
            write(nes, result, at: operand)
            tick(nes)
        case (.INX, _):  // incrementX
            nes.cpu.X = nes.cpu.X &+ 1
            tick(nes)
        case (.INY, _):  // incrementY
            nes.cpu.Y = nes.cpu.Y &+ 1
            tick(nes)
        case (.DEC, _):  // decrementMemory
            let result = read(nes, at: operand) &- 1
            nes.cpu.P.setZN(result)
            write(nes, result, at: operand)
            tick(nes)
        case (.DEX, _):  // decrementX
            nes.cpu.X = nes.cpu.X &- 1
            tick(nes)
        case (.DEY, _):  // decrementY
            nes.cpu.Y = nes.cpu.Y &- 1
            tick(nes)
        case (.ASL, .accumulator):  // arithmeticShiftLeft
            nes.cpu.P.remove([.C, .Z, .N])
            if nes.cpu.A[7] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.A <<= 1
            tick(nes)
        case (.ASL, _):  // arithmeticShiftLeft
            var data = read(nes, at: operand)
            nes.cpu.P.remove([.C, .Z, .N])
            if data[7] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            data <<= 1
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            tick(nes)
        case (.LSR, .accumulator):  // logicalShiftRight
            nes.cpu.P.remove([.C, .Z, .N])
            if nes.cpu.A[0] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.A >>= 1
            tick(nes)
        case (.LSR, _):  // logicalShiftRight
            var data = read(nes, at: operand)
            nes.cpu.P.remove([.C, .Z, .N])
            if data[0] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            data >>= 1
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            tick(nes)
        case (.ROL, .accumulator):  // rotateLeft
            let c = nes.cpu.A & 0x80
            var a = nes.cpu.A << 1
            if nes.cpu.P.contains(.C) {
                a |= 0x01
            }
            nes.cpu.P.remove([.C, .Z, .N])
            if c == 0x80 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.A = a
            tick(nes)
        case (.ROL, _):  // rotateLeft
            var data = read(nes, at: operand)
            let c = data & 0x80
            data <<= 1
            if nes.cpu.P.contains(.C) {
                data |= 0x01
            }
            nes.cpu.P.remove([.C, .Z, .N])
            if c == 0x80 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            tick(nes)
        case (.ROR, .accumulator):  // rotateRight
            let c = nes.cpu.A & 0x01
            var a = nes.cpu.A >> 1
            if nes.cpu.P.contains(.C) {
                a |= 0x80
            }
            nes.cpu.P.remove([.C, .Z, .N])
            if c == 1 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.A = a
            tick(nes)
        case (.ROR, _):  // rotateRight
            var data = read(nes, at: operand)
            let c = data & 0x01
            data >>= 1
            if nes.cpu.P.contains(.C) {
                data |= 0x80
            }
            nes.cpu.P.remove([.C, .Z, .N])
            if c == 1 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            tick(nes)
        case (.JMP, _):  // jump
            nes.cpu.PC = operand
        case (.JSR, _):  // jumpToSubroutine
            pushStack(nes, word: nes.cpu.PC &- 1)
            tick(nes)
            nes.cpu.PC = operand
        case (.RTS, _):  // returnFromSubroutine
            tick(nes, count: 3)
            nes.cpu.PC = pullStack(nes) &+ 1
        case (.RTI, _):  // returnFromInterrup
            // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
            // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
            tick(nes, count: 2)
            nes.cpu.P = CPU.Status(rawValue: pullStack(nes) & ~CPU.Status.B.rawValue | CPU.Status.R.rawValue)
            nes.cpu.PC = pullStack(nes)
        case (.BCC, _):  // branchIfCarryClear
            branch(nes, operand: operand, test: !nes.cpu.P.contains(.C))
        case (.BCS, _):  // branchIfCarrySet
            branch(nes, operand: operand, test: nes.cpu.P.contains(.C))
        case (.BEQ, _):  // branchIfEqual
            branch(nes, operand: operand, test: nes.cpu.P.contains(.Z))
        case (.BMI, _):  // branchIfMinus
            branch(nes, operand: operand, test: nes.cpu.P.contains(.N))
        case (.BNE, _):  // branchIfNotEqual
            branch(nes, operand: operand, test: !nes.cpu.P.contains(.Z))
        case (.BPL, _):  // branchIfPlus
            branch(nes, operand: operand, test: !nes.cpu.P.contains(.N))
        case (.BVC, _):  // branchIfOverflowClear
            branch(nes, operand: operand, test: !nes.cpu.P.contains(.V))
        case (.BVS, _):  // branchIfOverflowSet
            branch(nes, operand: operand, test: nes.cpu.P.contains(.V))
        case (.CLC, _):  // clearCarry
            nes.cpu.P.remove(.C)
            tick(nes)
        case (.CLD, _):  // clearDecimal
            nes.cpu.P.remove(.D)
            tick(nes)
        case (.CLI, _):  // clearInterrupt
            nes.cpu.P.remove(.I)
            tick(nes)
        case (.CLV, _):  // clearOverflow
            nes.cpu.P.remove(.V)
            tick(nes)
        case (.SEC, _):  // setCarryFlag
            nes.cpu.P.formUnion(.C)
            tick(nes)
        case (.SED, _):  // setDecimalFlag
            nes.cpu.P.formUnion(.D)
            tick(nes)
        case (.SEI, _):  // setInterruptDisable
            nes.cpu.P.formUnion(.I)
            tick(nes)
        case (.BRK, _):  // forceInterrupt
            pushStack(nes, word: nes.cpu.PC)
            // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
            // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
            pushStack(nes, nes.cpu.P.rawValue | CPU.Status.interruptedB.rawValue)
            tick(nes)
            nes.cpu.PC = readWord(nes, at: 0xFFFE)
        case (.NOP, _):  // doNothing
            tick(nes)
        case (.LAX, _):  // loadAccumulatorAndX
            let data = read(nes, at: operand)
            nes.cpu.A = data
            nes.cpu.X = data
        case (.SAX, _):  // storeAccumulatorAndX
            write(nes, nes.cpu.A & nes.cpu.X, at: operand)
        case (.DCP, _):  // decrementMemoryAndCompareAccumulator
            // decrementMemory excluding tick
            let result = read(nes, at: operand) &- 1
            nes.cpu.P.setZN(result)
            write(nes, result, at: operand)

            executeCMP(nes, operand: operand)
        case (.ISB, _):  // incrementMemoryAndSubtractWithCarry
            // incrementMemory excluding tick
            let result = read(nes, at: operand) &+ 1
            nes.cpu.P.setZN(result)
            write(nes, result, at: operand)
            executeSBC(nes, operand: operand)
        case (.SLO, _):  // arithmeticShiftLeftAndBitwiseORwithAccumulator
            // arithmeticShiftLeft excluding tick
            var data = read(nes, at: operand)
            nes.cpu.P.remove([.C, .Z, .N])
            if data[7] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            data <<= 1
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            executeORA(nes, operand: operand)
        case (.RLA, _):  // rotateLeftAndBitwiseANDwithAccumulator
            // rotateLeft excluding tick
            var data = read(nes, at: operand)
            let c = data & 0x80

            data <<= 1
            if nes.cpu.P.contains(.C) {
                data |= 0x01
            }

            nes.cpu.P.remove([.C, .Z, .N])
            if c == 0x80 {
                nes.cpu.P.formUnion(.C)
            }

            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)

            executeAND(nes, operand: operand)
        case (.SRE, _):  // logicalShiftRightAndBitwiseExclusiveOR
            // logicalShiftRight excluding tick
            var data = read(nes, at: operand)
            nes.cpu.P.remove([.C, .Z, .N])
            if data[0] == 1 {
                nes.cpu.P.formUnion(.C)
            }
            data >>= 1
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            executeEOR(nes, operand: operand)
        case (.RRA, _):  // rotateRightAndAddWithCarry
            // rotateRight excluding tick
            var data = read(nes, at: operand)
            let c = data & 0x01
            data >>= 1
            if nes.cpu.P.contains(.C) {
                data |= 0x80
            }
            nes.cpu.P.remove([.C, .Z, .N])
            if c == 1 {
                nes.cpu.P.formUnion(.C)
            }
            nes.cpu.P.setZN(data)
            write(nes, data, at: operand)
            executeAOR(nes, operand: operand)
        }
    }

    // swiftlint:disable cyclomatic_complexity
    func getOperand(_ nes: NES, _ addressingMode: AddressingMode) -> Operand {
        switch addressingMode {
        case .implicit:
            return 0x00
        case .accumulator:
            return nes.cpu.A.u16
        case .immediate:
            let operand = nes.cpu.PC
            nes.cpu.PC &+= 1
            return operand
        case .zeroPage:
            let operand = read(nes, at: nes.cpu.PC).u16 & 0xFF
            nes.cpu.PC &+= 1
            return operand
        case .zeroPageX:
            tick(nes)

            let operand = (read(nes, at: nes.cpu.PC).u16 &+ nes.cpu.X.u16) & 0xFF
            nes.cpu.PC &+= 1
            return operand
        case .zeroPageY:
            tick(nes)

            let operand = (read(nes, at: nes.cpu.PC).u16 &+ nes.cpu.Y.u16) & 0xFF
            nes.cpu.PC &+= 1
            return operand
        case .absolute:
            let operand = readWord(nes, at: nes.cpu.PC)
            nes.cpu.PC &+= 2
            return operand
        case .absoluteX(let penalty):
            let data = readWord(nes, at: nes.cpu.PC)
            let operand = data &+ nes.cpu.X.u16 & 0xFFFF
            nes.cpu.PC &+= 2

            if penalty {
                if pageCrossed(value: data, operand: nes.cpu.X) {
                    tick(nes)
                }
            } else {
                tick(nes)
            }

            return operand
        case .absoluteY(let penalty):
            let data = readWord(nes, at: nes.cpu.PC)
            let operand = data &+ nes.cpu.Y.u16 & 0xFFFF
            nes.cpu.PC &+= 2

            if penalty {
                if pageCrossed(value: data, operand: nes.cpu.Y) {
                    tick(nes)
                }
            } else {
                tick(nes)
            }
            return operand
        case .relative:
            let operand = read(nes, at: nes.cpu.PC).u16
            nes.cpu.PC &+= 1
            return operand
        case .indirect:
            let data = readWord(nes, at: nes.cpu.PC)
            let operand = readOnIndirect(nes, operand: data)
            nes.cpu.PC &+= 2
            return operand
        case .indexedIndirect:
            let data = read(nes, at: nes.cpu.PC)
            let operand = readOnIndirect(nes, operand: (data &+ nes.cpu.X).u16 & 0xFF)
            nes.cpu.PC &+= 1

            tick(nes)

            return operand
        case .indirectIndexed:
            let data = read(nes, at: nes.cpu.PC).u16
            let operand = readOnIndirect(nes, operand: data) &+ nes.cpu.Y.u16
            nes.cpu.PC &+= 1

            if pageCrossed(value: operand &- nes.cpu.Y.u16, operand: nes.cpu.Y) {
                tick(nes)
            }
            return operand
        }
    }
    // swiftlint:enable cyclomatic_complexity

    // MARK: - Operations

    func executeAND(_ nes: NES, operand: Operand) {
        nes.cpu.A &= read(nes, at: operand)
    }

    func executeEOR(_ nes: NES, operand: Operand) {
        nes.cpu.A ^= read(nes, at: operand)
    }

    func executeORA(_ nes: NES, operand: Operand) {
        nes.cpu.A |= read(nes, at: operand)
    }

    func executeAOR(_ nes: NES, operand: Operand) {
        let a = nes.cpu.A
        let val = read(nes, at: operand)
        var result = a &+ val

        if nes.cpu.P.contains(.C) {
            result &+= 1
        }

        nes.cpu.P.remove([.C, .Z, .V, .N])

        // http://www.righto.com/2012/12/the-6502-overflow-flag-explained.html
        let a7 = a[7]
        let v7 = val[7]
        let c6 = a7 ^ v7 ^ result[7]
        let c7 = (a7 & v7) | (a7 & c6) | (v7 & c6)

        if c7 == 1 {
            nes.cpu.P.formUnion(.C)
        }
        if c6 ^ c7 == 1 {
            nes.cpu.P.formUnion(.V)
        }

        nes.cpu.A = result
    }

    func executeSBC(_ nes: NES, operand: Operand) {
        let a = nes.cpu.A
        let val = ~read(nes, at: operand)
        var result = a &+ val

        if nes.cpu.P.contains(.C) {
            result &+= 1
        }

        nes.cpu.P.remove([.C, .Z, .V, .N])

        // http://www.righto.com/2012/12/the-6502-overflow-flag-explained.html
        let a7 = a[7]
        let v7 = val[7]
        let c6 = a7 ^ v7 ^ result[7]
        let c7 = (a7 & v7) | (a7 & c6) | (v7 & c6)

        if c7 == 1 {
            nes.cpu.P.formUnion(.C)
        }
        if c6 ^ c7 == 1 {
            nes.cpu.P.formUnion(.V)
        }

        nes.cpu.A = result
    }

    func executeCMP(_ nes: NES, operand: Operand) {
        let cmp = Int16(nes.cpu.A) &- Int16(read(nes, at: operand))

        nes.cpu.P.remove([.C, .Z, .N])
        nes.cpu.P.setZN(cmp)
        if 0 <= cmp {
            nes.cpu.P.formUnion(.C)
        } else {
            nes.cpu.P.remove(.C)
        }
    }

    func branch(_ nes: NES, operand: Operand, test: Bool) {
        if test {
            tick(nes)
            let pc = Int(nes.cpu.PC)
            let offset = Int(operand.i8)
            if pageCrossed(value: pc, operand: offset) {
                tick(nes)
            }
            nes.cpu.PC = UInt16(pc &+ offset)
        }
    }
}
