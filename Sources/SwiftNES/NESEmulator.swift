public struct NESEmulator {
    var nes: NES

    var lineRenderer: LineRenderer
    var audioBuffer: AudioBuffer

    var nestest: NESTest

    public init(withRenderer renderer: LineRenderer, withAudio audioBuffer: AudioBuffer) {
        self.nes = NES()
        self.lineRenderer = renderer
        self.audioBuffer = audioBuffer
        self.nestest = NESTest()
    }

    public mutating func runFrame() {
        let currentFrame = nes.ppu.frames

        repeat {
            step()
        } while currentFrame == nes.ppu.frames
    }

    public mutating func step() {
        #if nestest
            if !interruptLine.interrupted {
                nestest.before(nes: self)
            }
        #endif

        cpuStep(nes)

        #if nestest
            nestest.print(ppu: ppu, cycles: cpu.cycles)
            if interruptLine.interrupted {
                return
            }
        #endif
    }

    public mutating func insert(cartridge: Cartridge) {
        nes.cartridge = cartridge
        nes.ppuBus.cartridge = cartridge

        cpuPowerOn(nes)

        nes.interruptLine.clear([.NMI, .IRQ])
        nes.interruptLine.send(.RESET)

        nes.wram = [UInt8](repeating: 0x00, count: 32767)

        nes.ppu.reset()
        nes.lineBuffer.clear()

        nes.apu.reset()
    }

    public mutating func connect(controller1: Controller?, controller2: Controller?) {
        nes.controllerPort.port1 = controller1
        nes.controllerPort.port2 = controller2
    }
}

extension NESEmulator: CPUEmulator {
    func cpuRead(_ nes: NES, at address: UInt16) -> UInt8 {
        switch address {
        case 0x0000...0x1FFF:
            return nes.wram.read(at: address)
        case 0x2000...0x3FFF:
            return nes.ppu.read(from: ppuAddress(address))
        case 0x4000...0x4013, 0x4015:
            return nes.apu.read(from: address)
        case 0x4016, 0x4017:
            return nes.controllerPort.read(at: address)
        case 0x4020...0xFFFF:
            return nes.cartridge?.read(at: address) ?? 0x00
        default:
            return 0x00
        }
    }

    func cpuWrite(_ nes: NES, _ value: UInt8, at address: UInt16) {
        switch address {
        case 0x0000...0x07FF:
            nes.wram.write(value, at: address)
        case 0x2000...0x3FFF:
            nes.ppu.write(value, to: ppuAddress(address))
        case 0x4000...0x4013, 0x4015:
            nes.apu.write(value, to: address)
        case 0x4016:
            nes.controllerPort.write(value)
        case 0x4017:
            nes.controllerPort.write(value)
            nes.apu.write(value, to: address)
        case 0x4020...0xFFFF:
            nes.cartridge?.write(value, at: address)
        default:
            break
        }
    }

    func cpuTick(_ nes: NES) {
        nes.cpu.cycles += 1

        let cpuSteel = nes.apu.step(audioBuffer: audioBuffer, memoryReader: self)
        if cpuSteel {
            nes.cpu.cycles &+= 4
        }

        var ppuCycles = 3
        while 0 < ppuCycles {
            let currentLine = nes.ppu.line

            nes.ppu.step(writeTo: &nes.lineBuffer, interruptLine: nes.interruptLine)

            if currentLine != nes.ppu.line {
                lineRenderer.newLine(at: currentLine, by: &nes.lineBuffer)
            }

            ppuCycles &-= 1
        }
    }

    private func ppuAddress(_ address: UInt16) -> UInt16 {
        // repears every 8 bytes
        return 0x2000 &+ address % 8
    }
}

public protocol LineRenderer {
    func newLine(at: Int, by: inout LineBuffer)
}

extension NESEmulator: DMCMemoryReader {
    func readDMC(at address: UInt16) -> UInt8 {
        return 0
        /* return cpuRead(at: address) */
    }
}
