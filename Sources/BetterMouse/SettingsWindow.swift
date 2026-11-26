import AppKit
import BetterMouseCore

/// Janela de ajustes em AppKit puro. É criada ao abrir e solta ao fechar.
/// Cada controle grava direto no `SettingsStore`; o `AppController` chama `refresh()` depois de cada mudança.
@MainActor
final class SettingsWindowController: NSWindowController, NSTabViewDelegate,
    NSTableViewDataSource, NSTableViewDelegate {

    private unowned let app: AppController
    /// Aparelho escolhido no topo. nil = padrão para aparelhos novos.
    private var selection: DeviceKey?
    private var deviceKeys: [DeviceKey?] = []

    private let devicePopup = NSPopUpButton()
    private let deviceState = NSTextField(labelWithString: "")
    private let deviceBar = NSStackView()
    private let tabView = NSTabView()
    private var refreshers: [() -> Void] = []
    private var handlers: [Handler] = []
    private lazy var tabHeight = tabView.heightAnchor.constraint(equalToConstant: 400)

    // Lista de apps por linha.
    private let appsTable = NSTableView()
    private let removeAppButton = NSButton()
    private var appNames: [String: (name: String, icon: NSImage?)] = [:]

    init(app: AppController) {
        self.app = app
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.title = "Ajustes do BetterMouse"
        window.isReleasedWhenClosed = false   // quem solta é o AppController (settingsWindow = nil)
        super.init(window: window)
        selection = Self.initialSelection(app)
        build()
        refresh()
        // Altura da aba mais alta, já com as linhas escondidas pela curva escolhida.
        let maxPane = tabView.tabViewItems.compactMap { $0.view?.fittingSize.height }.max() ?? 400
        tabHeight.constant = maxPane + 40
        if let content = window.contentView { window.setContentSize(content.fittingSize) }
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("sem storyboard") }

    private static func initialSelection(_ app: AppController) -> DeviceKey? {
        if let k = app.monitor.lastActive, app.store.settings.devices[k] != nil { return k }
        if let k = app.monitor.connected.first?.key, app.store.settings.devices[k] != nil { return k }
        return app.store.settings.devices.keys.sorted { app.store.settings.devices[$0]!.name < app.store.settings.devices[$1]!.name }.first
    }

    // MARK: - Modelo

    private var device: DeviceSettings {
        guard let key = selection else { return app.store.settings.newDeviceDefaults }
        return app.store.settings.settings(for: key)
    }

    private var scroll: ScrollSettings { device.scroll }

    private func edit(_ change: (inout DeviceSettings) -> Void) {
        var s = app.store.settings
        if let key = selection {
            var d = s.settings(for: key)
            change(&d)
            s.devices[key] = d
        } else {
            change(&s.newDeviceDefaults)
        }
        app.store.settings = s
    }

    private func editScroll(_ change: (inout ScrollSettings) -> Void) { edit { change(&$0.scroll) } }

    // MARK: - Montagem

    private func build() {
        guard let content = window?.contentView else { return }

        let deviceLabel = NSTextField(labelWithString: "Aparelho:")
        devicePopup.target = self
        devicePopup.action = #selector(deviceChosen)
        deviceState.textColor = .secondaryLabelColor
        deviceState.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        deviceBar.orientation = .horizontal
        deviceBar.spacing = 8
        deviceBar.addArrangedSubview(deviceLabel)
        deviceBar.addArrangedSubview(devicePopup)
        deviceBar.addArrangedSubview(deviceState)

        tabView.delegate = self
        let panes: [(String, NSView)] = [
            ("Rolagem", scrollPane()),
            ("Por linha", lineModePane()),
            ("Cursor", pointerPane()),
            ("Botões", buttonsPane()),
            ("Geral", generalPane()),
        ]
        for (title, view) in panes {
            let item = NSTabViewItem(identifier: title)
            item.label = title
            item.view = view
            tabView.addTabViewItem(item)
        }

        for v in [deviceBar, tabView] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }
        NSLayoutConstraint.activate([
            deviceBar.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            deviceBar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            deviceBar.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -20),
            tabView.topAnchor.constraint(equalTo: deviceBar.bottomAnchor, constant: 12),
            tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            tabView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            tabHeight,
            content.widthAnchor.constraint(equalToConstant: 620),
        ])
    }

    /// Página com uma grade de linhas e o botão "Voltar ao padrão" embaixo.
    private func pane(_ grid: NSGridView, top: NSView? = nil, reset: (() -> Void)?) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 12, right: 16)
        if let top { stack.addArrangedSubview(top) }
        stack.addArrangedSubview(grid)
        if let reset {
            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
            stack.addArrangedSubview(spacer)
            let button = NSButton(title: "Voltar ao padrão…", target: nil, action: nil)
            bind(button) { [unowned self] _ in confirmReset(reset) }
            let row = NSStackView(views: [NSView(), button])
            row.orientation = .horizontal
            stack.addArrangedSubview(row)
            row.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 16).isActive = true
            row.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -16).isActive = true
        }
        return stack
    }

    /// Voltar ao padrão apaga o ajuste fino: pede confirmação antes, nomeando o aparelho e a aba.
    private func confirmReset(_ reset: @escaping () -> Void) {
        guard let window else { return }
        let tab = tabView.selectedTabViewItem?.label ?? ""
        let who = selection == nil ? "aparelhos novos" : device.name
        let alert = NSAlert()
        alert.messageText = "Voltar a aba “\(tab)” ao padrão?"
        alert.informativeText = "Os valores desta aba em \(who) voltam aos de fábrica. As outras abas não mudam."
        alert.addButton(withTitle: "Voltar ao padrão")
        alert.addButton(withTitle: "Cancelar")
        alert.beginSheetModal(for: window) { response in
            MainActor.assumeIsolated { if response == .alertFirstButtonReturn { reset() } }
        }
    }

    private func makeGrid() -> NSGridView {
        let grid = NSGridView(numberOfColumns: 3, rows: 0)
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).width = 260
        grid.column(at: 2).xPlacement = .leading
        grid.column(at: 2).width = 180   // largura fixa: o texto do valor muda sem empurrar a grade
        return grid
    }

    // MARK: Rolagem

    private func scrollPane() -> NSView {
        let grid = makeGrid()

        let direction = popup(["Padrão (como no Windows)", "Natural (como no trackpad)"])
        bind(direction) { [unowned self] c in
            let i = (c as! NSPopUpButton).indexOfSelectedItem
            editScroll { $0.direction = i == 0 ? .windows : .natural }
        }
        refreshers.append { [unowned self] in direction.selectItem(at: scroll.direction == .windows ? 0 : 1) }
        addRow(grid, "Direção:", direction)

        addSlider(grid, "Distância por passo:", min: 0.5, max: 10,
                  get: { $0.linesPerStep },
                  set: { $0.linesPerStep = ($1 * 10).rounded() / 10 },
                  text: { s in "\(Fmt.n(s.linesPerStep, 1)) linhas · \(Fmt.n(s.pixelsPerStep, 0)) px" })

        let animated = checkbox("Rolagem suave (animada)")
        bind(animated) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            editScroll { $0.animated = on }
        }
        refreshers.append { [unowned self] in animated.state = scroll.animated ? .on : .off }
        addRow(grid, "", animated).topPadding = 12

        let curve = popup(["Fluida", "Windows", "Linear"])
        let kinds: [CurveKind] = [.fluid, .chromiumWindows, .linear]
        bind(curve) { [unowned self] c in
            let k = kinds[(c as! NSPopUpButton).indexOfSelectedItem]
            editScroll { $0.curve = k }
        }
        let curveRow = addRow(grid, "Curva:", curve)
        let curveHelp = addHelp(grid, "Fluida: sobe rápido e para devagar. Windows: para seco, como no Chrome.")
        refreshers.append { [unowned self] in
            curve.selectItem(at: kinds.firstIndex(of: scroll.curve) ?? 0)
            curve.isEnabled = scroll.animated
        }
        _ = (curveRow, curveHelp)

        let attack = addSlider(grid, "Subida:", min: 5, max: 150,
                               get: { $0.fluidAttackMs }, set: { $0.fluidAttackMs = ($1 / 5).rounded() * 5 },
                               text: { "\(Fmt.n($0.fluidAttackMs, 0)) ms" })
        let attackHelp = addHelp(grid, "Subida: quanto tempo a rolagem leva para pegar velocidade.")
        let tail = addSlider(grid, "Cauda:", min: 40, max: 400,
                             get: { $0.fluidTailMs }, set: { $0.fluidTailMs = ($1 / 5).rounded() * 5 },
                             text: { "\(Fmt.n($0.fluidTailMs, 0)) ms" })
        let tailHelp = addHelp(grid, "Cauda: quanto tempo a rolagem leva para parar. Maior = mais solta.")
        let duration = addSlider(grid, "Duração:", min: 50, max: 600,
                                 get: { $0.durationMs }, set: { $0.durationMs = ($1 / 10).rounded() * 10 },
                                 text: { "\(Fmt.n($0.durationMs, 0)) ms" })
        let durationHelp = addHelp(grid, "Duração: tempo de cada passo da roda até parar.")
        refreshers.append { [unowned self] in
            let fluid = scroll.curve == .fluid
            for r in [attack, attackHelp, tail, tailHelp] { r.isHidden = !fluid }
            for r in [duration, durationHelp] { r.isHidden = fluid }
            for r in [attack, tail, duration] { setEnabled(r, scroll.animated) }
        }

        let gain = addSlider(grid, "Acelerar ao segurar:", min: 1, max: 4,
                             get: { $0.holdMaxGain }, set: { $0.holdMaxGain = ($1 * 10).rounded() / 10 },
                             text: { $0.holdMaxGain <= 1 ? "Desligada" : "até \(Fmt.n($0.holdMaxGain, 1))x" })
        gain.topPadding = 12
        addHelp(grid, "Rolar sem parar aumenta a distância até este valor. 1x = desligada.")
        let ramp = addSlider(grid, "Tempo até o máximo:", min: 200, max: 4000,
                             get: { $0.holdRampMs }, set: { $0.holdRampMs = ($1 / 100).rounded() * 100 },
                             text: { "\(Fmt.n($0.holdRampMs, 0)) ms" })
        refreshers.append { [unowned self] in setEnabled(ramp, scroll.holdMaxGain > 1) }

        addSlider(grid, "Juntar passos seguidos:", min: 0, max: 1000,
                  get: { $0.gestureHoldMs }, set: { $0.gestureHoldMs = ($1 / 10).rounded() * 10 },
                  text: { "\(Fmt.n($0.gestureHoldMs, 0)) ms" }).topPadding = 12
        addHelp(grid, "Passos da roda dentro deste tempo viram um só movimento. Menos trancos.")

        let shift = checkbox("Shift + roda rola para o lado")
        bind(shift) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            editScroll { $0.shiftMakesHorizontal = on }
        }
        refreshers.append { [unowned self] in shift.state = scroll.shiftMakesHorizontal ? .on : .off }
        addRow(grid, "Teclas:", shift).topPadding = 12

        let mods = checkbox("⌘, ⌥ ou ⌃ + roda: sem animação (zoom e atalhos)")
        bind(mods) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            editScroll { $0.modifiersSkipAnimation = on }
        }
        refreshers.append { [unowned self] in mods.state = scroll.modifiersSkipAnimation ? .on : .off }
        addRow(grid, "", mods)

        return pane(grid) { [unowned self] in app.store.reset(.scroll, for: selection) }
    }

    // MARK: Por linha

    private func lineModePane() -> NSView {
        let intro = helpLabel("Nestes apps a rolagem anda por linhas inteiras, como num terminal. "
            + "No Maestri, a rolagem vertical do canvas também anda por linhas.")
        intro.preferredMaxLayoutWidth = 556

        let nameCol = NSTableColumn(identifier: .init("name"))
        nameCol.title = "App"
        nameCol.width = 200
        let idCol = NSTableColumn(identifier: .init("id"))
        idCol.title = "Identificador"
        appsTable.addTableColumn(nameCol)
        appsTable.addTableColumn(idCol)
        appsTable.dataSource = self
        appsTable.delegate = self
        appsTable.rowHeight = 22
        appsTable.usesAlternatingRowBackgroundColors = true
        appsTable.style = .inset
        let scrollView = NSScrollView()
        scrollView.documentView = appsTable
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.heightAnchor.constraint(equalToConstant: 150).isActive = true
        scrollView.widthAnchor.constraint(equalToConstant: 556).isActive = true

        let add = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "Adicionar app")!,
                           target: nil, action: nil)
        add.bezelStyle = .smallSquare
        add.toolTip = "Adicionar um app aberto"
        bind(add) { [unowned self] c in showAddAppMenu(from: c as! NSButton) }
        removeAppButton.image = NSImage(systemSymbolName: "minus", accessibilityDescription: "Remover app")
        removeAppButton.bezelStyle = .smallSquare
        removeAppButton.toolTip = "Remover o app escolhido"
        bind(removeAppButton) { [unowned self] _ in removeSelectedApp() }
        let buttons = NSStackView(views: [add, removeAppButton])
        buttons.spacing = 0

        let list = NSStackView(views: [scrollView, buttons])
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0

        let top = NSStackView(views: [intro, list])
        top.orientation = .vertical
        top.alignment = .leading
        top.spacing = 10

        let grid = makeGrid()
        addSlider(grid, "Altura da linha:", min: 4, max: 60,
                  get: { $0.lineModePointsPerLine }, set: { $0.lineModePointsPerLine = $1.rounded() },
                  text: { s in
                      let lines = s.lineModePointsPerLine > 0 ? s.pixelsPerStep / s.lineModePointsPerLine : 0
                      return "\(Fmt.n(s.lineModePointsPerLine, 0)) px · ~\(Fmt.n(lines, 0)) linhas por passo"
                  })
        addHelp(grid, "Menor = mais linhas por passo da roda.")
        refreshers.append { [unowned self] in
            appsTable.reloadData()
            removeAppButton.isEnabled = appsTable.selectedRow >= 0
        }

        return pane(grid, top: top) { [unowned self] in
            let factory = SettingsStore.factoryDefault(for: selection).scroll
            editScroll {
                $0.lineModeApps = factory.lineModeApps
                $0.lineModePointsPerLine = factory.lineModePointsPerLine
            }
        }
    }

    private func appInfo(_ bundleID: String) -> (name: String, icon: NSImage?) {
        if let cached = appNames[bundleID] { return cached }
        var info: (String, NSImage?) = (bundleID, nil)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let name = FileManager.default.displayName(atPath: url.path)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 16, height: 16)
            info = (name.hasSuffix(".app") ? String(name.dropLast(4)) : name, icon)
        }
        appNames[bundleID] = info
        return info
    }

    private func showAddAppMenu(from button: NSButton) {
        let menu = NSMenu()
        let listed = Set(scroll.lineModeApps)
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { a -> (String, String, NSImage?)? in
                guard let id = a.bundleIdentifier, !listed.contains(id), id != Bundle.main.bundleIdentifier else { return nil }
                return (a.localizedName ?? id, id, a.icon)
            }
            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
        if apps.isEmpty {
            let none = NSMenuItem(title: "Nenhum outro app aberto", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        for (name, id, icon) in apps {
            let item = NSMenuItem(title: name, action: #selector(addAppFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            if let icon = icon?.copy() as? NSImage {
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let manual = NSMenuItem(title: "Digitar o identificador…", action: #selector(addAppManually), keyEquivalent: "")
        manual.target = self
        menu.addItem(manual)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func addAppFromMenu(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        addApp(id)
    }

    @objc private func addAppManually() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Adicionar app pelo identificador"
        alert.informativeText = "Exemplo: com.apple.Terminal"
        alert.addButton(withTitle: "Adicionar")
        alert.addButton(withTitle: "Cancelar")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = "com.empresa.app"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                let id = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if response == .alertFirstButtonReturn, !id.isEmpty { self?.addApp(id) }
            }
        }
    }

    private func addApp(_ id: String) {
        guard !scroll.lineModeApps.contains(id) else { return }
        editScroll { $0.lineModeApps.append(id) }
    }

    private func removeSelectedApp() {
        let row = appsTable.selectedRow
        guard row >= 0, row < scroll.lineModeApps.count else { return }
        editScroll { $0.lineModeApps.remove(at: row) }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { scroll.lineModeApps.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let apps = scroll.lineModeApps
        guard row < apps.count, let column = tableColumn else { return nil }
        let id = apps[row]
        let cell = NSTableCellView()
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingTail
        text.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(text)
        cell.textField = text
        if column.identifier.rawValue == "name" {
            let info = appInfo(id)
            text.stringValue = info.name
            let image = NSImageView(image: info.icon ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)!)
            image.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(image)
            cell.imageView = image
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 16),
                image.heightAnchor.constraint(equalToConstant: 16),
                text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 6),
            ])
        } else {
            text.stringValue = id
            text.textColor = .secondaryLabelColor
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2).isActive = true
        }
        NSLayoutConstraint.activate([
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -2),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeAppButton.isEnabled = appsTable.selectedRow >= 0
    }

    // MARK: Cursor

    private func pointerPane() -> NSView {
        let grid = makeGrid()

        let control = checkbox("Controlar a velocidade do cursor")
        bind(control) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            let fallback = SettingsStore.factoryDefault(for: selection).pointer.speed ?? 0.5
            edit { $0.pointer.speed = on ? ($0.pointer.speed ?? fallback) : nil }
        }
        refreshers.append { [unowned self] in control.state = device.pointer.speed != nil ? .on : .off }
        addRow(grid, "", control)
        addHelp(grid, "Desligado: o BetterMouse não mexe no cursor deste aparelho.")

        let slider = NSSlider(value: 0.5, minValue: 0, maxValue: 1, target: nil, action: nil)
        slider.isContinuous = true
        let field = NSTextField(string: "")
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 4
        formatter.maximumFractionDigits = 4
        formatter.minimum = 0
        formatter.maximum = 1
        field.formatter = formatter
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: 70).isActive = true
        bind(slider) { [unowned self] c in
            let v = ((c as! NSSlider).doubleValue * 10000).rounded() / 10000
            edit { $0.pointer.speed = v }
        }
        bind(field) { [unowned self] c in
            guard let n = formatter.number(from: (c as! NSTextField).stringValue) else { return }
            edit { $0.pointer.speed = min(1, max(0, n.doubleValue)) }
        }
        let speedRow = addRow(grid, "Velocidade:", slider, field)
        addHelp(grid, "De 0 (lento) a 1 (rápido). Muda na hora.")
        refreshers.append { [unowned self] in
            let speed = device.pointer.speed
            slider.doubleValue = speed ?? 0.5
            if field.currentEditor() == nil { field.stringValue = speed.map { formatter.string(from: NSNumber(value: $0)) ?? "" } ?? "" }
            setEnabled(speedRow, speed != nil)
        }

        let accel = checkbox("Aceleração do macOS")
        bind(accel) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            edit { $0.pointer.accelerationEnabled = on }
        }
        let accelRow = addRow(grid, "", accel)
        addHelp(grid, "Desligada: o cursor anda sempre na mesma proporção da mão.")
        refreshers.append { [unowned self] in
            accel.state = device.pointer.accelerationEnabled ? .on : .off
            setEnabled(accelRow, device.pointer.speed != nil)
        }

        return pane(grid) { [unowned self] in app.store.reset(.pointer, for: selection) }
    }

    // MARK: Botões

    private func buttonsPane() -> NSView {
        let grid = makeGrid()
        let back = checkbox("Voltar e avançar em todos os apps")
        bind(back) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            edit { $0.universalBackForward = on }
        }
        refreshers.append { [unowned self] in back.state = device.universalBackForward ? .on : .off }
        addRow(grid, "", back)
        addHelp(grid, "Os botões laterais voltam e avançam no navegador, no Finder e em outros apps.")
        addHelp(grid, "Ainda sem efeito nesta versão.")
        return pane(grid) { [unowned self] in app.store.reset(.buttons, for: selection) }
    }

    // MARK: Geral

    private func generalPane() -> NSView {
        let grid = makeGrid()

        let status = NSTextField(labelWithString: "")
        let icon = NSImageView()
        let openButton = NSButton(title: "Abrir Ajustes do Sistema…", target: nil, action: nil)
        bind(openButton) { _ in AccessibilityWatcher.openSettings() }
        let statusLine = NSStackView(views: [icon, status])
        statusLine.spacing = 6
        addRow(grid, "Acessibilidade:", statusLine)
        let help = addHelp(grid, "")
        let openRow = addRow(grid, "", openButton)
        refreshers.append { [unowned self] in
            let ok = app.permission.tapRunning
            let symbol = ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            icon.contentTintColor = ok ? .systemGreen : .systemOrange
            if app.preview {
                status.stringValue = "Prévia (sem tap)"
            } else if ok {
                status.stringValue = "Permitida. A rolagem suave está ativa."
            } else if AccessibilityWatcher.isTrusted {
                status.stringValue = "Permitida, ligando…"
            } else {
                status.stringValue = "Sem permissão"
            }
            (help.cell(at: 1).contentView as? NSTextField)?.stringValue = ok
                ? "O BetterMouse recebe a roda do mouse e o clique."
                : "Sem ela a rolagem suave não funciona. Depois de ligar, o BetterMouse começa sozinho."
            openRow.isHidden = ok
        }

        let login = checkbox("Abrir o BetterMouse ao ligar o Mac")
        bind(login) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            LaunchAtLogin.set(on)
            app.store.settings.launchAtLogin = LaunchAtLogin.isAvailable ? LaunchAtLogin.isEnabled : on
            refresh()
        }
        addRow(grid, "Início:", login)
        let loginHelp = addHelp(grid, "")
        refreshers.append {
            login.state = (LaunchAtLogin.isAvailable ? LaunchAtLogin.isEnabled : false) ? .on : .off
            login.isEnabled = LaunchAtLogin.isAvailable
            let text: String
            if !LaunchAtLogin.isAvailable {
                text = "Só funciona com o app instalado (BetterMouse.app)."
            } else if LaunchAtLogin.needsApproval {
                text = "Falta aprovar em Ajustes do Sistema → Geral → Itens de Início."
            } else {
                text = ""
            }
            (loginHelp.cell(at: 1).contentView as? NSTextField)?.stringValue = text
            loginHelp.isHidden = text.isEmpty
        }

        let pause = checkbox("Pausar o BetterMouse")
        bind(pause) { [unowned self] c in
            let on = (c as! NSButton).state == .on
            app.store.settings.paused = on
        }
        refreshers.append { [unowned self] in pause.state = app.store.settings.paused ? .on : .off }
        addRow(grid, "Pausa:", pause)
        addHelp(grid, "Pausado: a rolagem e o cursor voltam ao normal do macOS.")

        return pane(grid, reset: nil)
    }

    // MARK: - Aparelhos

    private func reloadDevices() {
        let s = app.store.settings
        let connected = app.monitor.connected.map(\.key)
        var keys: [DeviceKey] = []
        for k in connected where s.devices[k] != nil && !keys.contains(k) { keys.append(k) }
        let others = s.devices.keys.filter { !keys.contains($0) }
            .sorted { s.devices[$0]!.name.localizedCaseInsensitiveCompare(s.devices[$1]!.name) == .orderedAscending }
        keys += others
        let newKeys: [DeviceKey?] = keys + [nil]
        let titles = keys.map { s.devices[$0]!.name } + ["Aparelhos novos (padrão)"]
        let currentTitles = devicePopup.itemArray.filter { !$0.isSeparatorItem }.map(\.title)
        if newKeys != deviceKeys || titles != currentTitles {
            deviceKeys = newKeys
            devicePopup.removeAllItems()
            for (i, title) in titles.enumerated() {
                if i == titles.count - 1 { devicePopup.menu?.addItem(.separator()) }
                let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                item.tag = i
                devicePopup.menu?.addItem(item)
            }
        }
        if let sel = selection, !keys.contains(sel) { selection = keys.first }
        let index = deviceKeys.firstIndex(where: { $0 == selection }) ?? deviceKeys.count - 1
        devicePopup.selectItem(withTag: index)
        if (tabView.selectedTabViewItem?.identifier as? String) == "Geral" {
            deviceState.stringValue = "A aba Geral vale para todos os aparelhos."
        } else if let sel = selection {
            deviceState.stringValue = connected.contains(sel) ? "Conectado" : "Desconectado"
        } else {
            deviceState.stringValue = "Valem para aparelhos que ainda não apareceram."
        }
    }

    @objc private func deviceChosen() {
        let i = devicePopup.selectedTag()
        guard i >= 0, i < deviceKeys.count else { return }
        selection = deviceKeys[i]
        appsTable.deselectAll(nil)
        refresh()
    }

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        // A aba Geral vale para o app inteiro, não para um aparelho.
        let general = (tabViewItem?.identifier as? String) == "Geral"
        devicePopup.isEnabled = !general
        if general { deviceState.stringValue = "A aba Geral vale para todos os aparelhos." } else { reloadDevices() }
    }

    // MARK: - Atualizar

    func refresh() {
        reloadDevices()
        for r in refreshers { r() }
    }

    // MARK: - Peças

    private func checkbox(_ title: String) -> NSButton {
        NSButton(checkboxWithTitle: title, target: nil, action: nil)
    }

    private func popup(_ titles: [String]) -> NSPopUpButton {
        let p = NSPopUpButton()
        p.addItems(withTitles: titles)
        return p
    }

    private func helpLabel(_ text: String) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        l.textColor = .secondaryLabelColor
        return l
    }

    @discardableResult
    private func addRow(_ grid: NSGridView, _ label: String, _ control: NSView, _ trailing: NSView? = nil) -> NSGridRow {
        let l = NSTextField(labelWithString: label)
        if !label.isEmpty { control.setAccessibilityLabel(String(label.dropLast(label.hasSuffix(":") ? 1 : 0))) }
        let row = grid.addRow(with: [l, control, trailing ?? NSGridCell.emptyContentView])
        row.yPlacement = .center
        return row
    }

    /// Texto de ajuda numa linha só, embaixo do controle.
    @discardableResult
    private func addHelp(_ grid: NSGridView, _ text: String) -> NSGridRow {
        let l = helpLabel(text)
        l.preferredMaxLayoutWidth = 380
        let row = grid.addRow(with: [NSGridCell.emptyContentView, l, NSGridCell.emptyContentView])
        grid.mergeCells(inHorizontalRange: NSRange(location: 1, length: 2), verticalRange: NSRange(location: grid.numberOfRows - 1, length: 1))
        row.topPadding = -4
        return row
    }

    /// Controle deslizante com o valor e a unidade ao lado.
    @discardableResult
    private func addSlider(_ grid: NSGridView, _ label: String, min: Double, max: Double,
                           get: @escaping (ScrollSettings) -> Double,
                           set: @escaping (inout ScrollSettings, Double) -> Void,
                           text: @escaping (ScrollSettings) -> String) -> NSGridRow {
        let slider = NSSlider(value: min, minValue: min, maxValue: max, target: nil, action: nil)
        slider.isContinuous = true
        let value = NSTextField(labelWithString: "")
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        bind(slider) { [unowned self] c in
            let v = (c as! NSSlider).doubleValue
            editScroll { set(&$0, v) }
        }
        refreshers.append { [unowned self] in
            slider.doubleValue = get(scroll)
            value.stringValue = text(scroll)
        }
        return addRow(grid, label, slider, value)
    }

    private func setEnabled(_ row: NSGridRow, _ on: Bool) {
        for i in 0..<row.numberOfCells {
            let v = row.cell(at: i).contentView
            if let c = v as? NSControl, !(c is NSTextField && !(c as! NSTextField).isEditable) {
                c.isEnabled = on
            } else if let t = v as? NSTextField {
                t.textColor = on ? .labelColor : .disabledControlTextColor
            }
        }
    }

    /// Liga uma ação de controle a um bloco (o bloco fica guardado enquanto a janela existir).
    private func bind(_ control: NSControl, _ fn: @escaping (NSControl) -> Void) {
        let h = Handler(fn)
        handlers.append(h)
        control.target = h
        control.action = #selector(Handler.fire(_:))
    }
}

@MainActor
private final class Handler: NSObject {
    let fn: (NSControl) -> Void
    init(_ fn: @escaping (NSControl) -> Void) { self.fn = fn }
    @objc func fire(_ sender: NSControl) { fn(sender) }
}

/// Números no jeito brasileiro (vírgula decimal).
enum Fmt {
    static func n(_ v: Double, _ decimals: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.numberStyle = .decimal
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
}
