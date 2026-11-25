// Spike descartável: confirma se "contínuo sem fase" causa o bug de rolagem.
// Uso: spike-phases --mode nophase|phased [--seconds N]
import AppKit
import CoreGraphics

let ownMarker: Int64 = 0x424D
let pulses = 12
let totalPx = 100.0
let stepPx = totalPx / Double(pulses)
let interval = 0.150 / Double(pulses)

var mode = "nophase"
var seconds = 120.0
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    if a == "--mode", !args.isEmpty { mode = args.removeFirst() }
    else if a == "--seconds", !args.isEmpty { seconds = Double(args.removeFirst()) ?? 120 }
    else { print("uso: spike-phases --mode nophase|phased [--seconds N]"); exit(2) }
}
guard mode == "nophase" || mode == "phased" else { print("modo inválido: \(mode)"); exit(2) }
let phased = mode == "phased"

// Estado da animação
var remaining = 0          // pulsos que faltam
var sign = 1.0
var gestureOpen = false    // só no modo phased
var timer: Timer?
var lastDebug = Date.distantPast

func post(delta: Double, phase: CGScrollPhase?) {
    guard let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                           wheel1: 0, wheel2: 0, wheel3: 0) else { return }
    ev.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    ev.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: delta)
    ev.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: delta)
    ev.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(delta.rounded(.towardZero)))
    if let phase { ev.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue)) }
    ev.setIntegerValueField(.eventSourceUserData, value: ownMarker)
    ev.post(tap: .cgSessionEventTap)
}

func endGesture() {
    timer?.invalidate(); timer = nil
    remaining = 0
    if phased && gestureOpen {
        post(delta: 0, phase: .ended)
        gestureOpen = false
    }
}

func tick() {
    if remaining > 0 {
        remaining -= 1
        if phased {
            post(delta: sign * stepPx, phase: gestureOpen ? .changed : .began)
            gestureOpen = true
        } else {
            post(delta: sign * stepPx, phase: nil)
        }
    } else {
        endGesture()
    }
}

func startOrExtend(sign s: Double) {
    sign = s
    remaining += pulses
    if timer == nil {
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in tick() }
    }
}

let mask: CGEventMask = (1 << CGEventType.scrollWheel.rawValue) | (1 << CGEventType.leftMouseDown.rawValue)
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { return Unmanaged.passUnretained(event) }
    if event.getIntegerValueField(.eventSourceUserData) == ownMarker { return Unmanaged.passUnretained(event) }
    if type == .leftMouseDown {
        if remaining > 0 || gestureOpen { endGesture() }
        return Unmanaged.passUnretained(event)
    }
    if type == .scrollWheel {
        if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 {
            return Unmanaged.passUnretained(event) // trackpad etc.
        }
        let line = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        if Date().timeIntervalSince(lastDebug) >= 1 {
            lastDebug = Date()
            let inv = NSEvent(cgEvent: event)?.isDirectionInvertedFromDevice
            print("roda: lineDeltaY=\(line) isDirectionInvertedFromDevice=\(String(describing: inv))")
        }
        if line == 0 { return Unmanaged.passUnretained(event) }
        startOrExtend(sign: line > 0 ? 1 : -1)
        return nil
    }
    return Unmanaged.passUnretained(event)
}

guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                  options: .defaultTap, eventsOfInterest: mask,
                                  callback: callback, userInfo: nil) else {
    print("ERRO: não consegui abrir o event tap. Dê Acessibilidade ao Terminal (Ajustes > Privacidade e Segurança > Acessibilidade).")
    exit(1)
}
let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("spike-phases: modo=\(mode), \(Int(seconds)) s. Role a roda. Ctrl+C para sair.")

DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
    endGesture()
    print("tempo acabou; saindo.")
    exit(0)
}
signal(SIGINT, SIG_IGN)
let sigSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigSrc.setEventHandler { endGesture(); print("saindo."); exit(0) }
sigSrc.resume()
CFRunLoopRun()
