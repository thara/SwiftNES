import Foundation

protocol CPUEmulator {
    /// Read a byte at the given `address` on this memory
    func cpuRead(_ nes: NES, at address: UInt16) -> UInt8
    /// Write the given `value` at the `address` into this memory
    func cpuWrite(_ nes: NES, _ value: UInt8, at address: UInt16)

    func cpuTick(_ nes: NES)
}

extension CPUEmulator {
    func cpuStep(_ nes: NES) {
        switch nes.interruptLine.get() {
        case .RESET:
            reset(nes)
            nes.interruptLine.clear(.RESET)
        case .NMI:
            handleNMI(nes)
            nes.interruptLine.clear(.NMI)
        case .IRQ:
            if nes.cpu.P.contains(.I) {
                handleIRQ(nes)
                nes.interruptLine.clear(.IRQ)
            }
        case .BRK:
            if nes.cpu.P.contains(.I) {
                handleBRK(nes)
                nes.interruptLine.clear(.BRK)
            }
        default:
            let opcode = fetchOpcode(nes)
            let instruction = decode(opcode: opcode)
            execute(nes, instruction)
        }
    }

    func tick(_ nes: NES, count: UInt = 1) {
        for _ in 0..<count {
            cpuTick(nes)
        }
    }

    func read(_ nes: NES, at address: UInt16) -> UInt8 {
        tick(nes)
        return cpuRead(nes, at: address)
    }

    func write(_ nes: NES, _ value: UInt8, at address: UInt16) {
        if address == 0x4014 {  // OAMDMA
            writeOAM(nes, value)
            return
        }
        tick(nes)

        cpuWrite(nes, value, at: address)
    }

    // http://wiki.nesdev.com/w/index.php/PPU_registers#OAM_DMA_.28.244014.29_.3E_write
    func writeOAM(_ nes: NES, _ value: UInt8) {
        let start = value.u16 &* 0x100
        for address in start...(start &+ 0xFF) {
            let data = cpuRead(nes, at: address)
            cpuWrite(nes, data, at: 0x2004)
            tick(nes, count: 2)
        }

        // dummy cycles
        tick(nes)
        if nes.cpu.cycles % 2 == 1 {
            tick(nes)
        }
    }

    func readWord(_ nes: NES, at address: UInt16) -> UInt16 {
        return read(nes, at: address).u16 | (read(nes, at: address + 1).u16 << 8)
    }

    @inline(__always)
    func pushStack(_ nes: NES, _ value: UInt8) {
        write(nes, value, at: nes.cpu.S.u16 &+ 0x100)
        nes.cpu.S &-= 1
    }

    @inline(__always)
    func pushStack(_ nes: NES, word: UInt16) {
        pushStack(nes, UInt8(word >> 8))
        pushStack(nes, UInt8(word & 0xFF))
    }

    @inline(__always)
    func pullStack(_ nes: NES) -> UInt8 {
        nes.cpu.S &+= 1
        return read(nes, at: nes.cpu.S.u16 &+ 0x100)
    }

    @inline(__always)
    func pullStack(_ nes: NES) -> UInt16 {
        let lo: UInt8 = pullStack(nes)
        let ho: UInt8 = pullStack(nes)
        return ho.u16 &<< 8 | lo.u16
    }

    func fetchOpcode(_ nes: NES) -> OpCode {
        let opcode = read(nes, at: nes.cpu.PC)
        nes.cpu.PC &+= 1
        return opcode
    }

    func cpuPowerOn(_ nes: NES) {
        nes.cpu.A = 0
        nes.cpu.X = 0
        nes.cpu.Y = 0
        nes.cpu.S = 0xFD
        #if nestest
            // https://wiki.nesdev.com/w/index.php/CPU_power_up_state#cite_ref-1
            nes.cpu.P = CPU.Status(rawValue: 0x24)
        #else
            nes.cpu.P = CPU.Status(rawValue: 0x34)
        #endif
    }

    func readOnIndirect(_ nes: NES, operand: UInt16) -> UInt16 {
        let low = read(nes, at: operand).u16
        // Reproduce 6502 bug; http://nesdev.com/6502bugs.txt
        let high = read(nes, at: operand & 0xFF00 | ((operand &+ 1) & 0x00FF)).u16 &<< 8
        return low | high
    }
}

// MARK: - interrupt handling
extension CPUEmulator {
    func reset(_ nes: NES) {
        tick(nes, count: 5)
        #if nestest
            nes.cpu.PC = 0xC000
            tick(nes, count: 2)
        #else
            nes.cpu.PC = readWord(nes, at: 0xFFFC)
            nes.cpu.P.formUnion(.I)
            nes.cpu.S -= 3
        #endif
    }

    func handleNMI(_ nes: NES) {
        tick(nes, count: 2)

        pushStack(nes, word: nes.cpu.PC)
        // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
        // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
        pushStack(nes, nes.cpu.P.rawValue | CPU.Status.interruptedB.rawValue)
        nes.cpu.P.formUnion(.I)
        nes.cpu.PC = readWord(nes, at: 0xFFFA)
    }

    func handleIRQ(_ nes: NES) {
        tick(nes, count: 2)

        pushStack(nes, word: nes.cpu.PC)
        // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
        // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
        pushStack(nes, nes.cpu.P.rawValue | CPU.Status.interruptedB.rawValue)
        nes.cpu.P.formUnion(.I)
        nes.cpu.PC = readWord(nes, at: 0xFFFE)
    }

    func handleBRK(_ nes: NES) {
        tick(nes, count: 2)

        nes.cpu.PC &+= 1
        pushStack(nes, word: nes.cpu.PC)
        // https://wiki.nesdev.com/w/index.php/Status_flags#The_B_flag
        // http://visual6502.org/wiki/index.php?title=6502_BRK_and_B_bit
        pushStack(nes, nes.cpu.P.rawValue | CPU.Status.interruptedB.rawValue)
        nes.cpu.P.formUnion(.I)
        nes.cpu.PC = readWord(nes, at: 0xFFFE)
    }
}

func pageCrossed(value: UInt16, operand: UInt8) -> Bool {
    return pageCrossed(value: value, operand: operand.u16)
}

func pageCrossed(value: UInt16, operand: UInt16) -> Bool {
    return ((value &+ operand) & 0xFF00) != (value & 0xFF00)
}

func pageCrossed(value: Int, operand: Int) -> Bool {
    return ((value &+ operand) & 0xFF00) != (value & 0xFF00)
}
