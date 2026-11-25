# bettermouse-macos — plano de implementação

> **Para agentes:** SUB-SKILL OBRIGATÓRIA: use superpowers:subagent-driven-development (recomendado) ou superpowers:executing-plans para seguir este plano tarefa por tarefa. Os passos usam caixas (`- [ ]`) para acompanhar o progresso.

**Objetivo:** um app de barra de menus, em Swift, que substitui o LinearMouse. Ele faz a rolagem igual à do Windows sem o bug do clique no WhatsApp, mantém o cursor idêntico ao de hoje, liga voltar/avançar em todos os apps e gasta o mínimo de memória.

**Arquitetura:** um núcleo puro (`BetterMouseCore`, sem CoreGraphics nos tipos públicos) faz a matemática da animação, a sequência de fases e a classificação dos eventos. Por isso ele é testável sem permissões. Uma camada fina de sistema (`BetterMouseSystem`) liga esse núcleo ao event tap, ao `IOHIDManager`, às propriedades HID e ao timer de quadro. O app (`BetterMouse`) tem só o ícone da barra de menus e uma janela AppKit criada sob demanda.

**Tecnologias:** Swift 6.3 (Command Line Tools, sem Xcode), SwiftPM, swift-testing, AppKit, CoreGraphics (`CGEventTap`), IOKit HID (`IOHIDManager`, `IOHIDEventSystemClient` SPI), `CVDisplayLink`, `ServiceManagement` (`SMAppService`).

**Spec:** `docs/superpowers/specs/2026-11-25-bettermouse-design.md`. Quem executa lê o spec e este plano.

## Restrições globais

- macOS 26, Apple Silicon. `platforms: [.macOS(.v14)]` no `Package.swift`.
- Sem Xcode: build por `swift build`, testes por `scripts/test.sh` (mesmo truque do Falaí para o swift-testing das Command Line Tools).
- Assinatura: identidade `"Falai Dev"`. Fallback `-` só se ela não existir.
- Bundle id: `dev.marcofilho.bettermouse`. `LSUIElement = true`.
- Permissão pedida: só **Acessibilidade**. Se alguma tarefa descobrir que precisa de "Monitoramento de Entrada", ela para e avisa o Marco.
- Memória em repouso, sem janela: `phys_footprint` ≤ 15 MB. CPU em repouso: 0 %, nenhum timer vivo.
- Nenhum valor de comportamento só no código: todo valor do spec tem campo em `AppSettings` e controle na janela.
- Cursor: valores HID iguais aos de hoje (spec, seção 7):
  - Rapoo (`0x24ae`/`0x1416`/`2607-54L`): velocidade `0.5105` → `HIDPointerResolution` = `4976000`; `HIDMouseAcceleration` = `0`.
  - silakka54 (`0xfeed`/`0x0`/`vial:f64c2b3c`): velocidade `0.6323` → `4067043`; `HIDMouseAcceleration` = `0`.
- Código adaptado do LinearMouse (MIT) mantém o cabeçalho `// MIT License — adapted from LinearMouse (c) 2021-2026 LinearMouse`.
- Git flow: cada tarefa numa branch `feature/<n>-<nome>` saída de `develop`, com PR para `develop`. Sem atribuição a Claude em commits e PRs.
- Antes de testar no Mac real, o Marco desliga o LinearMouse (sair pelo ícone da barra de menus). Dois programas no mesmo evento dão resultado falso.

## Foco da revisão

As 5 situações que o spec implica, que mais podem afetar o Marco e que nenhum teste de tarefa cobriria sozinho:

1. **O Mac acorda ou o mouse reconecta** → a velocidade do cursor volta a ficar igual à da tabela. O teste fica na Tarefa 7 (`reappliesOnReconnect`).
2. **O macOS desliga o event tap por demora** (`tapDisabledByTimeout`) → o tap liga de novo sozinho. Sem isso, a rolagem para em silêncio. O teste fica na Tarefa 6 (`reenablesTapAfterTimeout`).
3. **Vários passos rápidos da roda durante a animação** → eles estendem o mesmo gesto (um `began` só) e a distância soma certo. O teste fica na Tarefa 3 (`fastNotchesExtendOneGesture`).
4. **Rolar com um botão segurado** (arrastar para selecionar texto) → o `mouseDown` fecha o gesto uma vez, e a rolagem durante o arraste continua a funcionar. O teste fica na Tarefa 6 (`scrollDuringDragStillWorks`).
5. **Sair do app ou pausar com um gesto aberto** → o app envia `ended` antes de parar. Nenhum app fica com o gesto preso. O teste fica na Tarefa 6 (`stopEndsOpenGesture`).

---

## Mapa de arquivos

```
Package.swift
scripts/build-app.sh            # monta e assina build/BetterMouse.app
scripts/test.sh                 # swift test com o swift-testing das CLT
Sources/BetterMouseCore/        # puro, sem permissões
  Settings.swift                # AppSettings, DeviceKey, DeviceSettings, ScrollSettings, PointerSettings, padrões
  PointerSpeed.swift            # velocidade 0…1 ↔ HIDPointerResolution (16.16)
  ScrollCurve.swift             # protocolo ScrollCurve + ChromiumWindowsCurve + LinearCurve
  ScrollAnimator.swift          # passos → deltas por quadro
  PhaseSequencer.swift          # deltas → fases began/changed/ended; interrupção por clique
  ScrollClassifier.swift        # evento de entrada → ação
  BackForward.swift             # decisão gesto de deslizar vs botão
Sources/BetterMouseSystem/      # liga o núcleo ao macOS
  SPI/IOKitSPI.h + module.modulemap   # IOHIDEventSystemClient/ServiceClient (adaptado do PointerKitC)
  GestureEvents.swift           # eventos de gesto que acompanham a rolagem e o deslizar (adaptado do GestureKit)
  ScrollEmitter.swift           # cria CGEvent de rolagem com fase e marca própria
  EventTap.swift                # CGEventTap, religa após timeout
  FrameClock.swift              # CVDisplayLink que só existe durante a animação
  ScrollEngine.swift            # orquestra classificador, animador, sequenciador, emissor e regra do clique
  DeviceMonitor.swift           # IOHIDManager: aparelhos de ponteiro, último aparelho ativo
  PointerApplier.swift          # grava HIDPointerResolution e HIDMouseAcceleration
Sources/BetterMouse/            # app
  main.swift, AppDelegate.swift, StatusItem.swift
  SettingsStore.swift           # UserDefaults
  SettingsWindow.swift          # janela AppKit criada sob demanda
  Permissions.swift, LaunchAtLogin.swift
Sources/spike-phases/main.swift # Tarefa 0, descartável
Tests/BetterMouseCoreTests/
Tests/BetterMouseSystemTests/
```

---

### Tarefa 0: Spike, confirmar a causa do bug (descartável)

**Arquivos:**
- Criar: `Sources/spike-phases/main.swift`, alvo executável `spike-phases` no `Package.swift`.

Este código não tem testes e não segue para o app. Ele só responde: "contínuo sem fase" causa o bug, e "fase completa + fim antes do clique" corrige?

- [ ] **Passo 1:** escrever um CLI que abre um `CGEventTap` (cabeça, sessão) para `scrollWheel` e `leftMouseDown`. Ele troca cada passo de roda discreto por 12 eventos de 100/12 px em ~150 ms, com 2 modos:
  - `--mode nophase`: `continuous = 1`, sem `scrollPhase`, sem `momentumPhase` (igual ao LinearMouse com o bouncing desligado);
  - `--mode phased`: `began` no 1.º evento, `changed` nos seguintes e `ended` com delta 0 no fim. No `leftMouseDown` com a animação viva, envia `ended` antes e só depois devolve o clique.
  Os eventos próprios levam `eventSourceUserData = 0x424D` e são ignorados pelo tap.
- [ ] **Passo 2:** `swift build --product spike-phases`. Rodar pelo Terminal, sem `sudo`. Se o tap não abrir, dar Acessibilidade ao Terminal.
- [ ] **Passo 3:** com o LinearMouse desligado, rodar `--mode nophase`. No WhatsApp, rolar e clicar numa mensagem durante a animação, 20 vezes. Anotar quantas vezes a tela volta.
- [ ] **Passo 4:** repetir com `--mode phased`. Anotar.
- [ ] **Passo 5:** escrever o resultado em `docs/spike-fases.md` (números das 2 rodadas e o que mais aconteceu, como mola nas bordas). Commit só desse arquivo e do spike.
- [ ] **Passo 6 (portão):** se `phased` não zerar o bug, **parar e falar com o Marco**. Se zerar, seguir. Se aparecer mola nas bordas em `phased`, anotar. A Tarefa 5 trata disso.

### Tarefa 1: Pacote, scripts e modelo de ajustes

**Arquivos:**
- Criar: `Package.swift`, `scripts/build-app.sh`, `scripts/test.sh`, `Sources/BetterMouseCore/Settings.swift`, `Sources/BetterMouseCore/PointerSpeed.swift`, `Sources/BetterMouse/main.swift` (só `NSApplication` com o ícone vazio na barra), `Tests/BetterMouseCoreTests/SettingsTests.swift`, `Tests/BetterMouseCoreTests/PointerSpeedTests.swift`.

**Interfaces (produz):**
```swift
public enum ScrollDirection: String, Codable, Sendable { case windows, natural }
public enum CurveKind: String, Codable, Sendable { case chromiumWindows, linear }
public struct DeviceKey: Codable, Hashable, Sendable { public var vendorID: Int; public var productID: Int; public var serial: String? }
public struct ScrollSettings: Codable, Equatable, Sendable {
    public var direction: ScrollDirection = .windows
    public var linesPerStep: Double = 3
    public var pixelsPerLine: Double          // valor da Tarefa 2; pixelsPerStep = linesPerStep * pixelsPerLine
    public var animated: Bool = true
    public var durationMs: Double             // valor da Tarefa 2
    public var curve: CurveKind = .chromiumWindows
    public var shiftMakesHorizontal: Bool = true
    public var modifiersSkipAnimation: Bool = true
    public var pixelsPerStep: Double { get }
}
public struct PointerSettings: Codable, Equatable, Sendable {
    public var speed: Double?                 // nil = não mexe no aparelho
    public var accelerationEnabled: Bool = false
}
public struct DeviceSettings: Codable, Equatable, Sendable {
    public var name: String
    public var scroll: ScrollSettings
    public var pointer: PointerSettings
    public var universalBackForward: Bool = true
}
public struct AppSettings: Codable, Equatable, Sendable {
    public var devices: [DeviceKey: DeviceSettings]
    public var newDeviceDefaults: DeviceSettings   // pointer.speed = nil
    public var launchAtLogin: Bool = true
    public var paused: Bool = false
    public static let initial: AppSettings
    public func settings(for key: DeviceKey) -> DeviceSettings   // aparelho desconhecido → newDeviceDefaults
}
public enum PointerSpeed {
    public static func resolution(fromSpeed v: Double) -> Double     // 1 / (1/1200 + v*(1/40 - 1/1200))
    public static func ioFixed(_ value: Double) -> Int32             // trunca, como IOFixed(x * 65536)
    public static func speed(fromResolution r: Double) -> Double     // inversa, limitada a 0…1
}
```

- [ ] **Passo 1: testes que falham**

```swift
@Test func rapooSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.5105)) == 4_976_000)
}
@Test func silakkaSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.6323)) == 4_067_043)
}
@Test func initialSettingsHaveCurrentDevices() {
    let rapoo = DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "2607-54L")
    let silakka = DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "vial:f64c2b3c")
    #expect(AppSettings.initial.settings(for: rapoo).pointer == PointerSettings(speed: 0.5105, accelerationEnabled: false))
    #expect(AppSettings.initial.settings(for: silakka).pointer == PointerSettings(speed: 0.6323, accelerationEnabled: false))
    #expect(AppSettings.initial.settings(for: rapoo).scroll.direction == .windows)
    #expect(AppSettings.initial.settings(for: rapoo).universalBackForward)
}
@Test func unknownDeviceDoesNotTouchPointer() {
    #expect(AppSettings.initial.settings(for: DeviceKey(vendorID: 1, productID: 2, serial: nil)).pointer.speed == nil)
}
@Test func settingsRoundTripThroughJSON() throws {
    let data = try JSONEncoder().encode(AppSettings.initial)
    #expect(try JSONDecoder().decode(AppSettings.self, from: data) == AppSettings.initial)
}
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA (tipos não existem).
- [ ] **Passo 3:** implementar os tipos acima. `pixelsPerLine` e `durationMs` usam por enquanto `100.0/3` e `150`. A Tarefa 2 troca pelos valores do Chromium. `scripts/build-app.sh` copia o do Falaí, troca nomes, bundle id e remove o whisper e o microfone.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA. `scripts/build-app.sh` → `build/BetterMouse.app` assinado com "Falai Dev" (`codesign -dv build/BetterMouse.app 2>&1 | grep Authority`).
- [ ] **Passo 5:** commit `feat: package, build scripts and settings model`.

### Tarefa 2: Curva do Chromium e animador

**Arquivos:**
- Criar: `Sources/BetterMouseCore/ScrollCurve.swift`, `Sources/BetterMouseCore/ScrollAnimator.swift`, `Tests/BetterMouseCoreTests/ScrollAnimatorTests.swift`, `docs/curva-chromium.md`.
- Modificar: `Sources/BetterMouseCore/Settings.swift` (padrões de `pixelsPerLine` e `durationMs`).

**Interfaces (produz):**
```swift
public protocol ScrollCurve: Sendable { func progress(at t: Double) -> Double }  // t e resultado em 0…1, progress(0)=0, progress(1)=1
public struct LinearCurve: ScrollCurve
public struct ChromiumWindowsCurve: ScrollCurve
public struct ScrollAnimator {
    public init(curve: any ScrollCurve, durationMs: Double)
    public mutating func addStep(pixels: Double, at timeMs: Double)   // soma ao destino e reinicia a curva a partir da posição atual
    public mutating func frame(at timeMs: Double) -> Double           // delta desde o último frame; 0 quando parado
    public var isActive: Bool { get }
    public mutating func stop()                                       // descarta o resto
}
```

- [ ] **Passo 1: pesquisa.** Ler no Chromium `cc/animation/scroll_offset_animation_curve.cc` (e o `ui/base/ui_base_features.cc` para a flag de "impulse" no Windows). Anotar em `docs/curva-chromium.md`, com links para o código:
  - qual curva vale para a roda no Windows;
  - os pontos da bezier;
  - a regra de duração;
  - quantos pixels o Chromium anda por passo no Windows a 100 % de escala.
  Se a regra de duração depender da distância, implementar a mesma regra.
- [ ] **Passo 2: testes que falham**

```swift
@Test func oneStepSumsExactlyToStepDistance() {
    var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
    a.addStep(pixels: 100, at: 0)
    let total = stride(from: 8.0, through: 200, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
    #expect(abs(total - 100) < 0.001)
    #expect(!a.isActive)
}
@Test func stepsDuringAnimationAccumulate() {
    var a = ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: 150)
    a.addStep(pixels: 100, at: 0)
    var total = a.frame(at: 50)
    a.addStep(pixels: 100, at: 50)
    total += stride(from: 58.0, through: 400, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
    #expect(abs(total - 200) < 0.001)
}
@Test func stopDiscardsRemainder() {
    var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
    a.addStep(pixels: 100, at: 0)
    _ = a.frame(at: 75)
    a.stop()
    #expect(!a.isActive)
    #expect(a.frame(at: 200) == 0)
}
@Test func negativeStepsScrollBack() {
    var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
    a.addStep(pixels: -100, at: 0)
    let total = stride(from: 8.0, through: 200, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
    #expect(abs(total + 100) < 0.001)
}
@Test func chromiumCurveEndpoints() {
    let c = ChromiumWindowsCurve()
    #expect(c.progress(at: 0) == 0); #expect(abs(c.progress(at: 1) - 1) < 1e-9)
}
```

- [ ] **Passo 3:** `scripts/test.sh` → FALHA.
- [ ] **Passo 4:** implementar. O último frame entrega exatamente o resto até o destino, para a soma fechar sem erro de arredondamento. Trocar os padrões de `pixelsPerLine`/`durationMs` pelos valores anotados no Passo 1.
- [ ] **Passo 5:** `scripts/test.sh` → PASSA.
- [ ] **Passo 6:** commit `feat: Chromium Windows scroll curve and animator`.

### Tarefa 3: Sequenciador de fases

**Arquivos:**
- Criar: `Sources/BetterMouseCore/PhaseSequencer.swift`, `Tests/BetterMouseCoreTests/PhaseSequencerTests.swift`.

**Interfaces (produz):**
```swift
public enum ScrollPhase: Equatable, Sendable { case began, changed, ended }
public struct PhasedDelta: Equatable, Sendable { public var phase: ScrollPhase; public var dx: Double; public var dy: Double }
public struct PhaseSequencer {
    public init()
    public mutating func next(dx: Double, dy: Double, animatorActive: Bool) -> [PhasedDelta]
    public mutating func interrupt() -> [PhasedDelta]   // gesto aberto → [ended(0,0)]; fechado → []
    public var gestureOpen: Bool { get }
}
```
Regras: o 1.º delta não zero abre com `began`. Os seguintes saem como `changed`. Quando `animatorActive` vira `false`, o último delta sai como `changed` e logo depois vem `ended(0,0)`. Nunca há momentum e nunca há um delta sem fase.

- [ ] **Passo 1: testes que falham**

```swift
@Test func gestureIsBeganChangedEnded() {
    var s = PhaseSequencer()
    #expect(s.next(dx: 0, dy: 10, animatorActive: true) == [.init(phase: .began, dx: 0, dy: 10)])
    #expect(s.next(dx: 0, dy: 10, animatorActive: true) == [.init(phase: .changed, dx: 0, dy: 10)])
    #expect(s.next(dx: 0, dy: 5, animatorActive: false) == [.init(phase: .changed, dx: 0, dy: 5), .init(phase: .ended, dx: 0, dy: 0)])
    #expect(!s.gestureOpen)
}
@Test func interruptClosesOpenGestureOnce() {
    var s = PhaseSequencer()
    _ = s.next(dx: 0, dy: 10, animatorActive: true)
    #expect(s.interrupt() == [.init(phase: .ended, dx: 0, dy: 0)])
    #expect(s.interrupt() == [])
}
@Test func fastNotchesExtendOneGesture() {   // Foco da revisão 3
    var s = PhaseSequencer()
    let phases = (0..<20).flatMap { _ in s.next(dx: 0, dy: 7, animatorActive: true) }.map(\.phase)
    #expect(phases.filter { $0 == .began }.count == 1)
    #expect(!phases.contains(.ended))
}
@Test func zeroDeltaWhileIdleEmitsNothing() {
    var s = PhaseSequencer()
    #expect(s.next(dx: 0, dy: 0, animatorActive: false) == [])
}
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5:** commit `feat: phase sequencer with click interruption`.

### Tarefa 4: Classificador de eventos

**Arquivos:**
- Criar: `Sources/BetterMouseCore/ScrollClassifier.swift`, `Tests/BetterMouseCoreTests/ScrollClassifierTests.swift`.

**Interfaces (produz):**
```swift
public struct ScrollInput: Sendable {
    public var isContinuous: Bool; public var hasPhase: Bool; public var hasMomentum: Bool
    public var isOwnEvent: Bool          // marca 0x424D
    public var lineDeltaY: Int; public var lineDeltaX: Int
    public var shift: Bool; public var command: Bool; public var control: Bool; public var option: Bool
}
public enum ScrollAction: Equatable, Sendable {
    case passThrough
    case flipOnly                        // mesma forma, só a direção ajustada
    case smooth(steps: Double, axis: Axis)
    public enum Axis: Sendable { case vertical, horizontal }
}
public enum ScrollClassifier {
    public static func classify(_ input: ScrollInput, settings: ScrollSettings, paused: Bool) -> ScrollAction
}
```
`steps` já traz o sinal final: com `.windows`, a roda para baixo dá número positivo de pixels para baixo. A Tarefa 5 converte para o sinal do `CGEvent`.

- [ ] **Passo 1: testes que falham.** Ajudantes do arquivo de teste: `s = ScrollSettings()` padrão; `wheel(y:x:shift:command:control:option:)` monta um `ScrollInput` discreto, sem fase e sem marca; `classify(_ i: ScrollInput, _ st: ScrollSettings = s)` chama `ScrollClassifier.classify(i, settings: st, paused: false)`.

```swift
@Test func trackpadPassesThrough() { #expect(classify(ScrollInput(isContinuous: true, hasPhase: true, ...)) == .passThrough) }
@Test func momentumPassesThrough() { /* hasMomentum: true */ #expect(... == .passThrough) }
@Test func ownEventsPassThrough() { /* isOwnEvent: true */ #expect(... == .passThrough) }
@Test func pausedPassesThrough() { #expect(ScrollClassifier.classify(wheel(y: -1), settings: s, paused: true) == .passThrough) }
@Test func wheelBecomesSmoothVertical() { #expect(ScrollClassifier.classify(wheel(y: -1), settings: s, paused: false) == .smooth(steps: 1, axis: .vertical)) }
@Test func naturalDirectionKeepsSign() { var n = s; n.direction = .natural; #expect(ScrollClassifier.classify(wheel(y: -1), settings: n, paused: false) == .smooth(steps: -1, axis: .vertical)) }
@Test func commandWheelIsFlipOnly() { #expect(classify(wheel(y: -1, command: true)) == .flipOnly) }
@Test func controlAndOptionAreFlipOnly() { /* control, option */ }
@Test func modifiersSmoothWhenSettingOff() { var m = s; m.modifiersSkipAnimation = false; #expect(classify(wheel(y: -1, command: true), m) == .smooth(steps: 1, axis: .vertical)) }
@Test func shiftWheelIsHorizontal() { #expect(classify(wheel(y: -1, shift: true)) == .smooth(steps: 1, axis: .horizontal)) }
@Test func tiltWheelPassesThrough() { /* lineDeltaX: 1, lineDeltaY: 0 */ #expect(... == .passThrough) }
@Test func animationOffIsFlipOnly() { var o = s; o.animated = false; #expect(classify(wheel(y: -1), o) == .flipOnly) }
```
O sinal de `wheel(y: -1)` segue o macOS com a rolagem natural ligada. Confirmar no Passo 3 da Tarefa 0 qual sinal a roda para baixo gera e fixar os testes nele.

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5:** commit `feat: scroll event classifier`.

### Tarefa 5: Emissor de eventos e eventos de gesto

**Arquivos:**
- Criar: `Sources/BetterMouseCore/SwipeSide.swift`, `Sources/BetterMouseSystem/SPI/IOKitSPI.h`, `Sources/BetterMouseSystem/SPI/module.modulemap` (alvo C `BetterMouseSPI`), `Sources/BetterMouseSystem/GestureEvents.swift`, `Sources/BetterMouseSystem/ScrollEmitter.swift`, `Tests/BetterMouseSystemTests/ScrollEmitterTests.swift`.

**Interfaces:**
- Consome: `PhasedDelta`, `ScrollPhase` (Tarefa 3).
- Produz:
```swift
public let ownEventMarker: Int64 = 0x424D
public struct ScrollEmitter {
    public init(post: @escaping (CGEvent) -> Void)
    public func emit(_ d: PhasedDelta, flags: CGEventFlags)       // rolagem contínua em pixels + eventos de gesto que acompanham
    public func makeScrollEvent(_ d: PhasedDelta, flags: CGEventFlags) -> CGEvent
    public func flip(_ event: CGEvent) -> CGEvent                  // .flipOnly: inverte os deltas de linha, ponto e pixel
}
public enum NavigationSwipe { public static func post(_ side: SwipeSide, using post: (CGEvent) -> Void) }
// Em BetterMouseCore/SwipeSide.swift (criado nesta tarefa, usado na Tarefa 8):
public enum SwipeSide: Sendable { case left, right }
```
Os eventos de gesto vêm do `GestureKit` do LinearMouse (`GestureEvent+Scroll.swift`, `GestureEvent+NavigationSwipe.swift`, `CGEventField+Extensions.swift`). O emissor imita `postGestureScrollCompanionsIfNeeded`: no `began` vão `mayBegin` e "série iniciada"; em cada evento vai o gesto da fase; no `ended` vai "série terminada".

- [ ] **Passo 1: testes que falham**

```swift
@Test func scrollEventCarriesPhaseAndMarker() {
    let e = ScrollEmitter(post: { _ in }).makeScrollEvent(.init(phase: .began, dx: 0, dy: 12), flags: [])
    #expect(e.getIntegerValueField(.scrollWheelEventIsContinuous) == 1)
    #expect(e.getIntegerValueField(.scrollWheelEventScrollPhase) == Int64(CGScrollPhase.began.rawValue))
    #expect(e.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0)
    #expect(e.getIntegerValueField(.eventSourceUserData) == ownEventMarker)
    #expect(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) != 0)
}
@Test func endedHasZeroDelta() { /* phase .ended → PointDeltaAxis1 == 0, ScrollPhase == ended */ }
@Test func beganPostsGestureCompanionsBeforeScroll() {
    var types: [UInt32] = []
    ScrollEmitter(post: { types.append($0.type.rawValue) }).emit(.init(phase: .began, dx: 0, dy: 12), flags: [])
    #expect(types.last == CGEventType.scrollWheel.rawValue)
    #expect(types.dropLast().allSatisfy { $0 == 29 })   // NSEventTypeGesture
}
@Test func flipInvertsAllDeltaFields() { /* evento discreto com linha 1 → linha -1, ponto e pixel invertidos */ }
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** portar o GestureKit (cabeçalho MIT) e implementar o emissor. Se a Tarefa 0 mostrou mola nas bordas, testar os 2 caminhos que o LinearMouse usa para bouncing e escolher o que tira a mola sem perder as fases. Anotar a escolha em `docs/spike-fases.md`.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5:** commit `feat: phased scroll emitter and gesture companions`.

### Tarefa 6: Event tap, relógio de quadro e motor de rolagem

**Arquivos:**
- Criar: `Sources/BetterMouseSystem/EventTap.swift`, `Sources/BetterMouseSystem/FrameClock.swift`, `Sources/BetterMouseSystem/ScrollEngine.swift`, `Tests/BetterMouseSystemTests/ScrollEngineTests.swift`.
- Modificar: `Sources/BetterMouse/main.swift` (liga o motor com `AppSettings.initial`).

**Interfaces:**
- Consome: `ScrollClassifier`, `ScrollAnimator`, `PhaseSequencer`, `ScrollEmitter`, `AppSettings`.
- Produz:
```swift
public protocol FrameClockProtocol: AnyObject { var onFrame: ((Double) -> Void)? { get set }; func start(); func stop(); var isRunning: Bool { get } }
public final class FrameClock: FrameClockProtocol          // CVDisplayLink criado no start, destruído no stop
public final class ScrollEngine {
    public init(settings: @escaping () -> AppSettings, deviceForEvent: @escaping () -> DeviceKey?, clock: FrameClockProtocol, emitter: ScrollEmitter)
    public func handle(_ event: CGEvent) -> CGEvent?        // nil = engolido; chamado pelo tap
    public func stop()                                       // fecha gesto aberto e para o relógio
}
public final class EventTap {
    public init(handler: @escaping (CGEvent) -> CGEvent?)
    public func start() -> Bool                             // false sem Acessibilidade
    public func stop()
    func handleSystemEvent(_ type: CGEventType)              // religa em tapDisabledByTimeout/ByUserInput
}
```
Máscara do tap: `scrollWheel`, `leftMouseDown`, `rightMouseDown`, `otherMouseDown`, `otherMouseUp` (este último fica para a Tarefa 8). A regra do clique: em qualquer `*MouseDown`, com `sequencer.gestureOpen`, o motor chama `animator.stop()`, emite `sequencer.interrupt()` e para o relógio. Só depois ele devolve o evento original.

- [ ] **Passo 1: testes que falham** (com um `FakeClock` que avança à mão e um emissor que grava os eventos num array `out`)

```swift
@Test func wheelStepIsSwallowedAndAnimated() { /* handle(discreto) == nil; clock.isRunning; após avançar 300 ms, out tem began…ended e soma de pixels == pixelsPerStep */ }
@Test func clickMidAnimationEndsGestureFirst() {
    // handle(roda); clock.tick(40); let r = engine.handle(leftMouseDown)
    #expect(r != nil)                                         // clique não é engolido
    #expect(out.last?.phase == .ended)                        // fim emitido antes de devolver o clique
    #expect(!clock.isRunning)
}
@Test func clickWithoutGestureDoesNothingExtra() { /* out vazio após handle(leftMouseDown) */ }
@Test func scrollDuringDragStillWorks() {   // Foco da revisão 4
    // handle(leftMouseDown); handle(roda); avançar → out tem began…ended com a distância certa
}
@Test func stopEndsOpenGesture() {          // Foco da revisão 5
    // handle(roda); tick(40); engine.stop() → out.last?.phase == .ended; !clock.isRunning
}
@Test func clockStopsWhenIdle() { /* após a animação acabar, clock.isRunning == false */ }
@Test func reenablesTapAfterTimeout() {     // Foco da revisão 2
    // EventTap com um wrapper injetável de CGEvent.tapEnable; handleSystemEvent(.tapDisabledByTimeout) → tapEnable(true) chamado
}
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar. O tap roda no run loop principal. O `onFrame` do `CVDisplayLink` despacha para a main. O relógio só existe enquanto `animator.isActive`.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5: teste real.** Com o LinearMouse desligado, rodar `build/BetterMouse.app`. No WhatsApp, rolar e clicar durante a animação, 20 vezes. A tela nunca volta e nenhum clique se perde. Com uma régua de tela, conferir que 1 passo anda a mesma distância no Safari, no Chrome, no WhatsApp, no Finder, no Terminal e no VS Code. Anotar em `docs/spike-fases.md`.
- [ ] **Passo 6:** commit `feat: event tap, frame clock and scroll engine with click rule`.

### Tarefa 7: Aparelhos e cursor

**Arquivos:**
- Criar: `Sources/BetterMouseSystem/DeviceMonitor.swift`, `Sources/BetterMouseSystem/PointerApplier.swift`, `Tests/BetterMouseSystemTests/PointerApplierTests.swift`.
- Modificar: `Sources/BetterMouse/main.swift` (o `deviceForEvent` do motor usa `DeviceMonitor.lastActive`).

**Interfaces:**
- Consome: `DeviceKey`, `PointerSettings`, `PointerSpeed`, SPI da Tarefa 5.
- Produz:
```swift
public struct ConnectedDevice: Sendable, Equatable { public var key: DeviceKey; public var name: String }
public protocol HIDPropertyWriter { func set(_ value: Int32?, key: String, for device: DeviceKey) -> Bool; func get(_ key: String, for device: DeviceKey) -> Int32? }
public final class DeviceMonitor {
    public init(onChange: @escaping ([ConnectedDevice]) -> Void)
    public var connected: [ConnectedDevice] { get }
    public var lastActive: DeviceKey? { get }                // atualizado pelo callback de valor de entrada
    public func start(); public func stop()
}
public final class PointerApplier {
    public init(writer: HIDPropertyWriter)
    public func apply(_ settings: PointerSettings, to device: DeviceKey)
    public func restoreOriginal(_ device: DeviceKey)          // usado por pausar e por accelerationEnabled
    public func deviceDidConnect(_ device: DeviceKey, settings: PointerSettings)
    public func systemDidWake(devices: [DeviceKey], settings: (DeviceKey) -> PointerSettings)
}
```
`DeviceMonitor`: um `IOHIDManager` que casa só com `GenericDesktop/Mouse` e `GenericDesktop/Pointer`, para não tocar a interface de teclado e não precisar de "Monitoramento de Entrada". `lastActive` muda quando chega X/Y/roda diferente de zero, igual a `Device.swift` do LinearMouse. O `HIDPropertyWriter` real usa `IOHIDEventSystemClient` e `IOHIDServiceClientSetProperty`, como o `PointerDevice.setDynamicProperty` do LinearMouse. A aceleração usa a chave de `HIDPointerAccelerationType` do serviço (no Rapoo, `HIDMouseAcceleration`).

- [ ] **Passo 1: testes que falham** (com um `FakeWriter` que grava as chamadas)

```swift
@Test func appliesRapooValues() {
    applier.apply(PointerSettings(speed: 0.5105, accelerationEnabled: false), to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 0)
}
@Test func nilSpeedWritesNothing() { /* speed nil → nenhuma chamada */ }
@Test func savesOriginalBeforeFirstWriteAndRestores() { /* get devolve 3_000_000 e 196_608; apply; restoreOriginal → valores originais regravados */ }
@Test func reappliesOnReconnect() {          // Foco da revisão 1
    // apply; w.reset(); deviceDidConnect(rapoo, settings) → valores da tabela regravados
}
@Test func reappliesOnWake() { /* systemDidWake → mesmos valores regravados para cada aparelho */ }
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar. Ouvir `NSWorkspace.didWakeNotification` no app e chamar `systemDidWake`.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5: aceitação do cursor.** Com o LinearMouse desligado e o app ligado, rodar:
  ```
  hidutil property --matching '{"VendorID":0x24ae,"ProductID":0x1416}' --get HIDMouseAcceleration
  ```
  O resultado esperado é `0` no serviço de ponteiro. Ler `HIDPointerResolution` pelo writer real e conferir `4976000` e `4067043`. Depois, o Marco usa o mouse e confirma que não sente diferença. Se ele sentir, **parar**.
- [ ] **Passo 6:** commit `feat: device monitor and pointer settings identical to LinearMouse`.

### Tarefa 8: Voltar e avançar universal

**Arquivos:**
- Criar: `Sources/BetterMouseCore/BackForward.swift`, `Tests/BetterMouseCoreTests/BackForwardTests.swift`.
- Modificar: `Sources/BetterMouseSystem/ScrollEngine.swift` (o `otherMouseDown/Up` dos botões 3 e 4 passa pela decisão).

**Interfaces (produz):**
```swift
public enum BackForwardAction: Equatable, Sendable { case passThrough, swipe(SwipeSide), swallow }   // SwipeSide vem da Tarefa 5
public enum BackForward {
    public static let gestureApps = ["com.apple.*", "com.binarynights.ForkLift*", "org.mozilla.firefox", "com.operasoftware.Opera"]
    public static func decide(button: Int, isDown: Bool, frontmostBundleID: String?, enabled: Bool) -> BackForwardAction
}
```
O botão 3 (índice CG do "voltar") vira `swipe(.left)` no `down`, e o `up` correspondente é `swallow`. O botão 4 vira `swipe(.right)`. Em app fora da lista, ou com o ajuste desligado, o evento fica em `passThrough`. O motor posta o deslizar com `NavigationSwipe.post` (Tarefa 5).

- [ ] **Passo 1: testes que falham**

```swift
@Test func safariBackIsSwipe() { #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: true) == .swipe(.left)) }
@Test func safariBackUpIsSwallowed() { #expect(BackForward.decide(button: 3, isDown: false, frontmostBundleID: "com.apple.Safari", enabled: true) == .swallow) }
@Test func chromeKeepsButton() { #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.google.Chrome", enabled: true) == .passThrough) }
@Test func forwardIsRightSwipe() { #expect(BackForward.decide(button: 4, isDown: true, frontmostBundleID: "com.apple.finder", enabled: true) == .swipe(.right)) }
@Test func disabledPassesThrough() { #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: false) == .passThrough) }
@Test func otherButtonsPassThrough() { #expect(BackForward.decide(button: 2, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: true) == .passThrough) }
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar e ligar no motor. O motor lê o app da frente por `NSWorkspace.shared.frontmostApplication` em cache, atualizado por notificação e não a cada evento.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5: teste real.** Os botões laterais do mouse e as teclas `KC_BTN4/5` do teclado devem voltar e avançar no Safari, no Chrome, no Finder e no WhatsApp. Se o WhatsApp não reagir a nenhum dos 2 caminhos, anotar e avisar o Marco no PR.
- [ ] **Passo 6:** commit `feat: universal back and forward`.

### Tarefa 9: Barra de menus, janela de ajustes e persistência

**Arquivos:**
- Criar: `Sources/BetterMouse/AppDelegate.swift`, `StatusItem.swift`, `SettingsStore.swift`, `SettingsWindow.swift`, `Permissions.swift`, `LaunchAtLogin.swift`, `Tests/BetterMouseCoreTests/SettingsStoreTests.swift` (o `SettingsStore` fica no Core se for puro; se usar AppKit, o teste fica no alvo do app).
- Modificar: `Sources/BetterMouse/main.swift`.

**Interfaces:**
- Consome: tudo das tarefas anteriores.
- Produz:
```swift
public final class SettingsStore {
    public init(defaults: UserDefaults)
    public var settings: AppSettings { get set }              // grava JSON na chave "settings.v1" a cada set
    public func resetScroll(for key: DeviceKey); public func resetPointer(for key: DeviceKey); public func resetButtons(for key: DeviceKey)
    public func registerIfNew(_ device: ConnectedDevice)      // aparelho novo entra com newDeviceDefaults e o nome dele
}
```
A janela tem 4 seções: **Rolagem**, **Cursor**, **Botões** (por aparelho, com seletor de aparelho no topo) e **Geral**. Cada campo de `ScrollSettings`, `PointerSettings`, `universalBackForward`, `launchAtLogin` e `paused` tem um controle, e cada seção tem um botão "Voltar ao padrão". O campo de distância mostra as linhas e o valor em pixels. Na seção **Geral** fica o estado da Acessibilidade e um botão que abre `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`. Usar AppKit puro (decisão do Claude, pela memória). A janela é criada ao abrir e solta ao fechar (`isReleasedWhenClosed = true`, sem referência forte guardada). Com `paused = true`, o motor faz `stop()`, o tap deixa tudo passar e o `PointerApplier.restoreOriginal` roda em cada aparelho.

- [ ] **Passo 1: testes que falham**

```swift
@Test func firstLaunchUsesInitial() { #expect(SettingsStore(defaults: freshSuite()).settings == .initial) }
@Test func changesPersist() {
    let d = freshSuite(); let a = SettingsStore(defaults: d)
    a.settings.devices[rapoo]!.scroll.linesPerStep = 5
    #expect(SettingsStore(defaults: d).settings.devices[rapoo]!.scroll.linesPerStep == 5)
}
@Test func resetScrollKeepsPointer() {
    // muda scroll e pointer do rapoo; resetScroll(rapoo) → scroll == padrão inicial do rapoo; pointer continua mudado
}
@Test func newDeviceRegisteredWithDefaults() {
    // registerIfNew(ConnectedDevice(key: x, name: "Novo")) → settings(for: x).name == "Novo", pointer.speed == nil
}
@Test func corruptStoredDataFallsBackToInitial() { /* grava "lixo" na chave → settings == .initial */ }
```

- [ ] **Passo 2:** `scripts/test.sh` → FALHA.
- [ ] **Passo 3:** implementar a loja, a barra de menus (Abrir ajustes…, Pausar, Sair), a janela e o "abrir com o Mac" (`SMAppService.mainApp.register()`/`unregister()`). Sair chama `engine.stop()` antes de terminar.
- [ ] **Passo 4:** `scripts/test.sh` → PASSA.
- [ ] **Passo 5: teste real.** Mudar cada controle e ver o efeito na hora, sem reiniciar o app. Fechar e abrir o app e conferir que os ajustes ficaram. Rodar a skill `impeccable` (critique) na janela, corrigir o que ela apontar e listar os pontos no PR.
- [ ] **Passo 6:** commit `feat: menu bar, settings window and persistence`.

### Tarefa 10: Medição final e troca do LinearMouse

**Arquivos:**
- Modificar: `README.md` (o que o app faz, como montar, como instalar em `/Applications`, permissões), `docs/spike-fases.md` (resultados finais).

- [ ] **Passo 1:** `scripts/build-app.sh` e copiar para `/Applications/BetterMouse.app`. Ligar "abrir com o Mac".
- [ ] **Passo 2: memória.** Com o app aberto há 10 min, sem janela: `footprint -p $(pgrep -x BetterMouse) | head -3`. O esperado é ≤ 15 MB. Abrir e fechar a janela 5 vezes e medir de novo. A diferença deve ser ≤ 2 MB. Se passar do limite, medir com `heap`/`leaks` e cortar antes de seguir.
- [ ] **Passo 3: CPU.** Em repouso, `top -pid <pid> -l 5 -s 2` mostra 0,0 %. `sudo powermetrics --samplers tasks -i 2000 -n 3 | grep BetterMouse` mostra 0 wakeups/s.
- [ ] **Passo 4: testes de sucesso do spec (seção 9).** Fazer de novo os testes do WhatsApp (20 cliques), da distância nos 6 apps, de voltar/avançar e dos valores do cursor. Anotar os números.
- [ ] **Passo 5:** o Marco tira o LinearMouse dos itens de login e usa só o BetterMouse por 1 dia. Depois, medir a memória de novo: o crescimento deve ser ≤ 1 MB.
- [ ] **Passo 6:** commit `docs: README and final measurements`.
