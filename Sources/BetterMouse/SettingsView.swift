import BetterMouseCore
import SwiftUI

/// Janela de ajustes no padrão dos Ajustes do Sistema: barra lateral com o aparelho e as páginas,
/// e cada página em formulário agrupado. Tudo grava na hora.
struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 210, ideal: 220, max: 260)
        } detail: {
            Group {
                switch model.page {
                case .scroll: ScrollPage(model: model)
                case .lineMode: LineModePage(model: model)
                case .pointer: PointerPage(model: model)
                case .buttons: ButtonsPage(model: model)
                case .general: GeneralPage(model: model)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(model.page.title)
            .navigationSubtitle(model.page.perDevice ? model.selectedEntry.name : "Todos os aparelhos")
        }
        .frame(minWidth: 720, minHeight: 540)
    }
}

// MARK: - Barra lateral

private struct Sidebar: View {
    @Bindable var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            DevicePicker(model: model)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 8)
            List(selection: Binding(get: { model.page }, set: { if let p = $0 { model.page = p } })) {
                ForEach(SettingsModel.Page.allCases) { page in
                    Label {
                        Text(page.title)
                    } icon: {
                        SettingsIcon(symbol: page.symbol, tint: page.tint)
                    }
                    .tag(page)
                }
            }
            .listStyle(.sidebar)
            StatusFooter(model: model)
        }
    }
}

/// Ícone quadrado colorido, como o dos Ajustes do Sistema.
struct SettingsIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }
}

/// Aparelho escolhido: as páginas Rolagem, Terminais, Cursor e Botões valem só para ele.
private struct DevicePicker: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let current = model.selectedEntry
        Menu {
            let list = model.devices
            Section("Conectados") {
                ForEach(list.filter { $0.connected }) { item($0) }
            }
            let others = list.filter { !$0.connected && $0.key != nil }
            if !others.isEmpty {
                Section("Desconectados") { ForEach(others) { item($0) } }
            }
            Divider()
            if let new = list.last { item(new) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: current.symbol)
                    .font(.system(size: 18))
                    .frame(width: 28, height: 28)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(current.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle(current))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quaternary.opacity(0.6)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("Escolha o aparelho que você quer ajustar")
        .accessibilityLabel("Aparelho: \(current.name)")
    }

    private func subtitle(_ e: SettingsModel.DeviceEntry) -> String {
        if e.key == nil { return "Padrão para aparelhos que ainda não apareceram" }
        return e.connected ? "Conectado" : "Desconectado"
    }

    private func item(_ e: SettingsModel.DeviceEntry) -> some View {
        Button {
            model.selection = e.key
        } label: {
            Label(e.name, systemImage: e.key == model.selection ? "checkmark" : e.symbol)
        }
    }
}

private struct StatusFooter: View {
    @Bindable var model: SettingsModel

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        if !model.permissionOK { return .orange }
        return model.paused ? .gray : .green
    }

    private var text: String {
        if !model.permissionOK { return "Falta permissão" }
        return model.paused ? "Pausado" : "Ativo"
    }
}

// MARK: - Peças comuns

/// Controle deslizante com o valor à direita e as pontas em palavras (curta / longa).
private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let low: String
    let high: String
    let format: (Double) -> String
    var help: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer()
                Text(format(value))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { value },
                                  set: { v in value = step.map { (v / $0).rounded() * $0 } ?? v }),
                   in: range) { Text(title) }
                minimumValueLabel: { Text(low) } maximumValueLabel: { Text(high) }
            .labelsHidden()
            .font(.caption)
            .foregroundStyle(.secondary)
            if let help {
                Text(help)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Botão de restaurar com confirmação (diz o que volta e para qual aparelho).
private struct ResetSection: View {
    let title: String
    let what: String
    let device: String
    let action: () -> Void
    @State private var asking = false

    var body: some View {
        Section {
            HStack {
                Spacer()
                Button(title) { asking = true }
            }
        }
        .confirmationDialog("\(title.replacingOccurrences(of: "…", with: ""))?", isPresented: $asking) {
            Button("Restaurar", role: .destructive, action: action)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("\(what) de \(device) voltam aos valores de fábrica. O resto não muda.")
        }
    }
}

private func ms(_ v: Double) -> String { "\(Int(v.rounded())) ms" }

private func decimal(_ v: Double, _ places: Int) -> String {
    v.formatted(.number.precision(.fractionLength(places)).locale(Locale(identifier: "pt_BR")))
}

// MARK: - Rolagem

private struct ScrollPage: View {
    @Bindable var model: SettingsModel
    @State private var showFine = ProcessInfo.processInfo.environment["BETTERMOUSE_SNAPSHOT"] != nil

    var body: some View {
        let s = model.scroll
        Form {
            Section {
                StylePicker(model: model)
                ScrollPreview(settings: s)
            } header: {
                Text("Estilo")
            } footer: {
                if model.style == .custom {
                    Text("Personalizado: você mudou o ajuste fino. Escolha um estilo para voltar a um padrão.")
                }
            }

            Section("Distância e direção") {
                SliderRow(title: "Distância de cada passo da roda",
                          value: model.scroll(\.linesPerStep), range: 0.5...8, step: 0.1,
                          low: "Curta", high: "Longa",
                          format: { "\(Int(($0 * s.pixelsPerLine).rounded())) px · \(decimal($0, 1)) linhas" },
                          help: "A mesma distância vale em todos os apps.")
                Picker("Direção", selection: model.scroll(\.direction)) {
                    Text("Como no Windows").tag(ScrollDirection.windows)
                    Text("Natural, como no trackpad").tag(ScrollDirection.natural)
                }
                .pickerStyle(.radioGroup)
            }

            Section {
                DisclosureGroup("Ajuste fino", isExpanded: $showFine) {
                    FineTuning(model: model)
                }
            } footer: {
                if !showFine {
                    Text("Arranque, desaceleração, aceleração ao segurar e teclas modificadoras.")
                }
            }

            ResetSection(title: "Restaurar padrões da rolagem…", what: "Os ajustes de rolagem",
                         device: model.selectedEntry.name) { model.reset(.scroll) }
        }
    }
}

private struct StylePicker: View {
    @Bindable var model: SettingsModel

    private func info(_ style: ScrollStyle) -> (String, String) {
        switch style {
        case .smooth: ("Suave", "Começa rápido e para devagar")
        case .extraSmooth: ("Bem suave", "Desliza por mais tempo")
        case .windows: ("Windows", "Igual ao Chrome no Windows")
        case .instant: ("Sem animação", "Pula na hora, sem deslizar")
        case .custom: ("Personalizado", "")
        }
    }

    var body: some View {
        let current = model.style
        HStack(spacing: 10) {
            ForEach(ScrollStyle.presets, id: \.self) { style in
                let (name, desc) = info(style)
                let selected = current == style
                Button { model.apply(style) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        StyleCurve(settings: preview(style), color: selected ? .accentColor : .secondary)
                            .frame(height: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.system(size: 12, weight: .semibold))
                            Text(desc).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(2, reservesSpace: true)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1),
                                      lineWidth: selected ? 2 : 1))
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name). \(desc)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    private func preview(_ style: ScrollStyle) -> ScrollSettings {
        var s = model.scroll
        style.apply(to: &s)
        return s
    }
}

private struct FineTuning: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let s = model.scroll
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Animar a rolagem", isOn: model.scroll(\.animated))
            if s.animated {
                Picker("Tipo de animação", selection: model.scroll(\.curve)) {
                    Text("Fluida").tag(CurveKind.fluid)
                    Text("Windows").tag(CurveKind.chromiumWindows)
                    Text("Linear").tag(CurveKind.linear)
                }
                if s.curve == .fluid {
                    SliderRow(title: "Arranque", value: model.scroll(\.fluidAttackMs), range: 10...120, step: 5,
                              low: "Imediato", high: "Suave", format: ms,
                              help: "Quanto tempo a rolagem leva para pegar velocidade.")
                    SliderRow(title: "Desaceleração", value: model.scroll(\.fluidTailMs), range: 40...400, step: 10,
                              low: "Curta", high: "Longa", format: ms,
                              help: "Quanto tempo a página continua deslizando depois do passo. Maior = mais solta.")
                } else {
                    SliderRow(title: "Duração de cada passo", value: model.scroll(\.durationMs), range: 80...500,
                              step: 10, low: "Rápida", high: "Lenta", format: ms)
                }
            }

            Divider()

            Toggle(isOn: Binding(get: { s.holdMaxGain > 1 },
                                 set: { on in model.edit { $0.scroll.holdMaxGain = on ? 2 : 1 } })) {
                Text("Acelerar ao rolar sem parar")
                Text("Útil para teclas de rolagem: segurar a tecla aumenta a distância aos poucos.")
            }
            if s.holdMaxGain > 1 {
                SliderRow(title: "Velocidade máxima", value: model.scroll(\.holdMaxGain), range: 1.2...4, step: 0.1,
                          low: "1,2×", high: "4×", format: { "\(decimal($0, 1))×" })
                SliderRow(title: "Tempo até a velocidade máxima", value: model.scroll(\.holdRampMs),
                          range: 300...4000, step: 100, low: "Rápido", high: "Devagar",
                          format: { "\(decimal($0 / 1000, 1)) s" })
            }

            Divider()

            SliderRow(title: "Juntar passos rápidos", value: model.scroll(\.gestureHoldMs), range: 0...600, step: 10,
                      low: "Nunca", high: "Mais tempo", format: ms,
                      help: "Passos da roda dentro deste tempo viram um movimento só. Evita trancos ao rolar rápido.")

            Divider()

            Toggle("Shift + roda rola para o lado", isOn: model.scroll(\.shiftMakesHorizontal))
            Toggle(isOn: model.scroll(\.modifiersSkipAnimation)) {
                Text("⌘, ⌥ ou ⌃ + roda rola sem animação")
                Text("Assim o zoom e outros atalhos com a roda continuam precisos.")
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Terminais

private struct LineModePage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let s = model.scroll
        Form {
            Section {
                if s.lineModeApps.isEmpty {
                    Text("Nenhum app. Adicione um terminal para a rolagem nele ter a mesma distância dos outros apps.")
                        .foregroundStyle(.secondary)
                }
                ForEach(s.lineModeApps, id: \.self) { id in
                    let info = SettingsModel.appInfo(id)
                    HStack(spacing: 10) {
                        Group {
                            if let icon = info.icon { Image(nsImage: icon).resizable() }
                            else { Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary) }
                        }
                        .frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(info.name)
                            Text(id).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) { model.removeLineApp(id) } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 15))
                        }
                        .buttonStyle(.plain)
                        .help("Tirar \(info.name) da lista")
                        .accessibilityLabel("Tirar \(info.name) da lista")
                    }
                }
                HStack {
                    Spacer()
                    Menu("Adicionar app…") {
                        let running = model.runningAppsToAdd
                        if !running.isEmpty {
                            Section("Apps abertos") {
                                ForEach(running, id: \.id) { app in
                                    Button { model.addLineApp(app.id) } label: {
                                        if let icon = app.icon { Label { Text(app.name) } icon: { Image(nsImage: icon) } }
                                        else { Text(app.name) }
                                    }
                                }
                            }
                            Divider()
                        }
                        Button("Escolher no Finder…") { model.pickAppFromFinder() }
                    }
                    .fixedSize()
                }
            } header: {
                Text("Apps que rolam por linha")
            } footer: {
                Text("Terminais rolam linhas inteiras e contam cada movimento como pelo menos uma linha. Nestes apps o BetterMouse envia só linhas inteiras, para a distância ficar igual à dos outros apps. No Maestri, isso vale também para a rolagem vertical do quadro.")
            }

            Section("Altura da linha") {
                SliderRow(title: "Pontos por linha", value: model.scroll(\.lineModePointsPerLine), range: 6...40, step: 1,
                          low: "Mais linhas", high: "Menos linhas",
                          format: { v in
                              let lines = s.pixelsPerStep / max(v, 1)
                              return "\(Int(v)) px · ~\(Int(lines.rounded())) linhas por passo"
                          },
                          help: "Ajuste até um passo da roda andar no terminal o mesmo que nos outros apps.")
            }

            ResetSection(title: "Restaurar padrões da rolagem…", what: "Os ajustes de rolagem, incluindo esta lista,",
                         device: model.selectedEntry.name) { model.reset(.scroll) }
        }
    }
}

// MARK: - Cursor

private struct PointerPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let p = model.device.pointer
        Form {
            Section {
                Toggle(isOn: Binding(get: { p.speed != nil },
                                     set: { on in model.edit { $0.pointer.speed = on ? (p.speed ?? 0.5) : nil } })) {
                    Text("Definir a velocidade do cursor")
                    Text("Ligado: o cursor deste aparelho fica sempre nesta velocidade. Desligado: vale a dos Ajustes do Sistema.")
                }
                if p.speed != nil {
                    SliderRow(title: "Velocidade",
                              value: Binding(get: { model.device.pointer.speed ?? 0.5 },
                                             set: { v in model.edit { $0.pointer.speed = v } }),
                              range: 0...1, low: "Lenta", high: "Rápida",
                              format: { decimal($0, 4) })
                }
            } header: {
                Text("Velocidade")
            }

            Section {
                Toggle(isOn: model.pointer(\.accelerationEnabled)) {
                    Text("Aceleração do macOS")
                    Text("Desligada: o cursor anda sempre a mesma distância para o mesmo movimento da mão, como no Windows sem \"aumentar precisão\".")
                }
            } header: {
                Text("Aceleração")
            }

            ResetSection(title: "Restaurar padrões do cursor…", what: "A velocidade e a aceleração",
                         device: model.selectedEntry.name) { model.reset(.pointer) }
        }
    }
}

// MARK: - Botões

private struct ButtonsPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { model.device.universalBackForward },
                                     set: { v in model.edit { $0.universalBackForward = v } })) {
                    Text("Botões laterais voltam e avançam")
                    Text("No navegador, no Finder e em outros apps.")
                }
                .disabled(true)
            } header: {
                Text("Voltar e avançar")
            } footer: {
                Label("Ainda não funciona nesta versão. Esta parte chega na próxima atualização.", systemImage: "clock")
            }
        }
    }
}

// MARK: - Geral

private struct GeneralPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section("Permissão") {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: model.permissionOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(model.permissionOK ? .green : .orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.headline)
                        Text(detail).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !model.permissionOK {
                            Button("Abrir Ajustes do Sistema…") { model.openAccessibility() }
                                .padding(.top, 4)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Funcionamento") {
                Toggle(isOn: Binding(get: { model.paused }, set: { model.setPaused($0) })) {
                    Text("Pausar o BetterMouse")
                    Text("A rolagem e o cursor voltam ao normal do macOS até você desligar a pausa.")
                }
                Toggle(isOn: Binding(get: { LaunchAtLogin.isAvailable && LaunchAtLogin.isEnabled },
                                     set: { model.setLaunchAtLogin($0) })) {
                    Text("Abrir ao ligar o Mac")
                    if let note = loginNote { Text(note) }
                }
                .disabled(!LaunchAtLogin.isAvailable)
            }

            Section {
                LabeledContent("Versão", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
            }
        }
    }

    private var title: String {
        if model.isPreview { return "Prévia" }
        if model.permissionOK { return "Acessibilidade permitida" }
        return model.permissionTrusted ? "Permitida, ligando…" : "Falta a permissão de Acessibilidade"
    }

    private var detail: String {
        if model.isPreview { return "Modo de prévia: a rolagem do sistema não muda." }
        if model.permissionOK { return "O BetterMouse recebe a roda do mouse e os cliques. A rolagem suave está ativa." }
        return "Sem ela, a rolagem suave não funciona. Ligue o BetterMouse na lista de Acessibilidade. Ele começa sozinho, sem reabrir."
    }

    private var loginNote: String? {
        if !LaunchAtLogin.isAvailable { return "Só funciona com o app instalado na pasta Aplicativos." }
        if LaunchAtLogin.needsApproval { return "Falta aprovar em Ajustes do Sistema › Geral › Itens de Início." }
        return nil
    }
}
