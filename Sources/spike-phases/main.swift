// Spike descartável: confirma se "contínuo sem fase" causa o bug de rolagem.
// Uso: spike-phases --mode nophase|phased [--seconds N]
import AppKit
import CoreGraphics

let ownMarker: Int64 = 0x424D
let notchPx = 110.0          // distância total por passo da roda
let interval = 0.008         // cadência de 8 ms, igual ao LinearMouse
let tau = 0.120              // constante de tempo do decaimento exponencial
let stopBelow = 0.05         // a cauda acaba quando |delta fixo| < 0.05

var mode = "nophase"
var seconds = 120.0
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    if a == "--mode", !args.isEmpty { mode = args.removeFirst() }
    else if a == "--seconds", !args.isEmpty { seconds = Double(args.removeFirst()) ?? 120 }
    else { print("uso: spike-phases --mode nophase|phased|phased-noclick [--seconds N]"); exit(2) }
}
guard ["nophase", "phased", "phased-noclick"].contains(mode) else { print("modo inválido: \(mode)"); exit(2) }
let usesPhases = mode != "nophase"
let clickStops = mode == "phased"

// Estado da animação
var remaining = 0.0        // distância (px) ainda por entregar
var gestureOpen = false
var timer: Timer?
var lastDebug = Date.distantPast

func post(fixed: Double, phase: CGScrollPhase?) {
    guard let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                           wheel1: 0, wheel2: 0, wheel3: 0) else { return }
    let point = fixed.rounded(.towardZero)   // cauda: ponto 0 com fixo fracionário
    ev.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    ev.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixed)
    ev.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: point)
    ev.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(point))
    if let phase { ev.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue)) }
    ev.setIntegerValueField(.eventSourceUserData, value: ownMarker)
    ev.post(tap: .cgSessionEventTap)
}

func closeGesture() {
    if usesPhases && gestureOpen {
        post(fixed: 0, phase: .ended)
        gestureOpen = false
    }
}

func stopAnimation() {
    timer?.invalidate(); timer = nil
    remaining = 0
    closeGesture()
}

func tick() {
    let step = remaining * (1 - exp(-interval / tau))
    if abs(step) < stopBelow {
        stopAnimation()
        return
    }
    remaining -= step
    if usesPhases {
        post(fixed: step, phase: gestureOpen ? .changed : .began)
        gestureOpen = true
    } else {
        post(fixed: step, phase: nil)
    }
}

func addNotch(sign: Double) {
    remaining += sign * notchPx
    if timer == nil {
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in tick() }
    }
}

let mask: CGEventMask = (1 << CGEventType.scrollWheel.rawValue) | (1 << CGEventType.leftMouseDown.rawValue)
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { return Unmanaged.passUnretained(event) }
    if event.getIntegerValueField(.eventSourceUserData) == ownMarker { return Unmanaged.passUnretained(event) }
    if type == .leftMouseDown {
        if clickStops, timer != nil || gestureOpen { stopAnimation() }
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
        addNotch(sign: line > 0 ? 1 : -1)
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
    stopAnimation()
    print("tempo acabou; saindo.")
    exit(0)
}
signal(SIGINT, SIG_IGN)
let sigSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigSrc.setEventHandler { stopAnimation(); print("saindo."); exit(0) }
sigSrc.resume()
CFRunLoopRun()
