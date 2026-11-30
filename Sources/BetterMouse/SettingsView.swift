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
            if current.key != nil && !current.connected {
                Divider()
                Button("Esquecer \(current.name)…") { model.confirmForget = true }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: current.symbol)
                    .font(.system(size: 18))
                    .frame(width: 28, height: 28)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(current.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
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
        .confirmationDialog("Esquecer \(current.name)?", isPresented: $model.confirmForget) {
            Button("Esquecer", role: .destructive) { model.forgetSelected() }
        } message: {
            Text("Os ajustes deste aparelho serão apagados. Se ele conectar de novo, entra com os padrões.")
        }
        .accessibilityLabel("Aparelho: \(current.name)")
    }

    private func subtitle(_ e: SettingsModel.DeviceEntry) -> String {
        if e.key == nil { return "Padrão dos próximos" }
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
            .accessibilityLabel(title)
            .accessibilityValue(format(value))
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

/// Botão de restaurar fora de cartão, no canto direito, com confirmação.
private struct ResetSection: View {
    let title: String
    let what: String
    let device: String
    let action: () -> Void
    @State private var asking = false

    var body: some View {
        Section {
        } footer: {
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

private func lines(_ v: Double) -> String {
    v == 1 ? "1 linha de texto" : "\(decimal(v, v.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1)) linhas de texto"
}

// MARK: - Rolagem

private struct ScrollPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let s = model.scroll
        Form {
            if model.selectionIsContinuous { ContinuousNotice() }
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
                SliderRow(title: "Distância de cada passo do scroll",
                          value: model.scroll(\.linesPerStep), range: 0.5...8, step: 0.1,
                          low: "Curta", high: "Longa", format: lines,
                          help: "A mesma distância vale em todos os apps.")
                    .help("\(Int(s.pixelsPerStep.rounded())) pontos por passo")
                Picker("Ao girar o scroll para baixo", selection: model.scroll(\.direction)) {
                    Text("A página desce").tag(ScrollDirection.windows)
                    Text("A página sobe (natural, como no trackpad)").tag(ScrollDirection.natural)
                }
                .pickerStyle(.radioGroup)
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ajuste fino")
                        Text(fineSummary(s)).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Ajustar…") { model.showFineTuning = true }
                }
            }

            ResetSection(title: "Restaurar padrões do scroll…", what: "Os ajustes do scroll",
                         device: model.selectedEntry.name) { model.reset(.scroll) }
        }
        .sheet(isPresented: $model.showFineTuning) { FineTuningSheet(model: model) }
    }

    private func fineSummary(_ s: ScrollSettings) -> String {
        var parts: [String] = []
        if s.animated { parts.append(s.curve == .fluid ? "Desaceleração \(ms(s.fluidTailMs))" : "Duração \(ms(s.durationMs))") }
        parts.append(s.holdMaxGain > 1 ? "acelera até \(decimal(s.holdMaxGain, 1))×" : "sem aceleração")
        return parts.joined(separator: " · ")
    }
}

private struct StylePicker: View {
    @Bindable var model: SettingsModel

    private func info(_ style: ScrollStyle) -> (String, String) {
        switch style {
        case .smooth: ("Suave", "Começa rápido e para devagar")
        case .extraSmooth: ("Bem suave", "Desliza por mais tempo")
        case .windows: ("Windows", "Para logo, sem deslizar")
        case .instant: ("Sem animação", "Pula na hora")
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
                            .frame(height: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(name).font(.system(size: 12, weight: .semibold))
                                if style == .smooth {
                                    Text("padrão").font(.system(size: 9, weight: .medium))
                                        .padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(Capsule().fill(.quaternary))
                                        .foregroundStyle(.secondary)
                                }
                            }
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
                .focusable()
                .onKeyPress(keys: [.space, .return]) { _ in model.apply(style); return .handled }
                .accessibilityLabel("\(name). \(desc)")
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Estilo do scroll")
    }

    private func preview(_ style: ScrollStyle) -> ScrollSettings {
        var s = model.scroll
        style.apply(to: &s)
        return s
    }
}

/// Folha "Ajuste fino": só os parâmetros do estilo escolhido, em seções nativas.
private struct FineTuningSheet: View {
    @Bindable var model: SettingsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = model.scroll
        VStack(spacing: 0) {
            Form {
                Section {
                    if !s.animated {
                        Text("O estilo Sem animação não tem movimento para ajustar.")
                            .foregroundStyle(.secondary)
                    } else if s.curve == .fluid {
                        SliderRow(title: "Arranque", value: model.scroll(\.fluidAttackMs), range: 10...120, step: 5,
                                  low: "Imediato", high: "Suave", format: ms,
                                  help: "Quanto tempo o scroll leva para pegar velocidade.")
                        SliderRow(title: "Desaceleração", value: model.scroll(\.fluidTailMs), range: 40...400, step: 10,
                                  low: "Curta", high: "Longa", format: ms,
                                  help: "Quanto tempo a página continua deslizando depois do passo. Maior = mais solta.")
                    } else {
                        SliderRow(title: "Duração de cada passo", value: model.scroll(\.durationMs), range: 80...500,
                                  step: 10, low: "Rápida", high: "Lenta", format: ms)
                    }
                } header: {
                    Text("Movimento do estilo \(styleName)")
                }

                Section {
                    Toggle(isOn: Binding(get: { s.holdMaxGain > 1 },
                                         set: { on in model.edit { $0.scroll.holdMaxGain = on ? 2 : 1 } })) {
                        Text("Acelerar ao usar o scroll sem parar")
                        Text("Segurar a tecla de scroll, ou girar o scroll sem parar, aumenta a distância aos poucos.")
                    }
                    if s.holdMaxGain > 1 {
                        SliderRow(title: "Velocidade máxima", value: model.scroll(\.holdMaxGain), range: 1.2...4,
                                  step: 0.1, low: "Pouca", high: "Muita", format: { "até \(decimal($0, 1))×" })
                        SliderRow(title: "Tempo até a velocidade máxima", value: model.scroll(\.holdRampMs),
                                  range: 300...4000, step: 100, low: "Rápido", high: "Devagar",
                                  format: { "\(decimal($0 / 1000, 1)) s" })
                    }
                } header: {
                    Text("Scroll sem parar")
                }

                Section {
                    SliderRow(title: "Juntar passos rápidos", value: model.scroll(\.gestureHoldMs), range: 0...600,
                              step: 10, low: "Nunca", high: "Mais tempo", format: ms,
                              help: "Passos do scroll dentro deste tempo viram um movimento só. Evita trancos no scroll rápido.")
                } header: {
                    Text("Scroll rápido")
                }

                Section {
                    Toggle("Shift + scroll anda para o lado", isOn: model.scroll(\.shiftMakesHorizontal))
                    Toggle(isOn: model.scroll(\.modifiersSkipAnimation)) {
                        Text("⌘, ⌥ ou ⌃ + scroll anda sem animação")
                        Text("Assim o zoom e outros atalhos com o scroll continuam precisos.")
                    }
                } header: {
                    Text("Atalhos com o scroll")
                }
            }
            .formStyle(.grouped)
            HStack {
                Text("As mudanças valem na hora.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("OK") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 520, height: 600)
    }

    private var styleName: String {
        switch model.style {
        case .smooth: "Suave"
        case .extraSmooth: "Bem suave"
        case .windows: "Windows"
        case .instant: "Sem animação"
        case .custom: "Personalizado"
        }
    }
}

// MARK: - Terminais

private struct LineModePage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        let s = model.scroll
        Form {
            if model.selectionIsContinuous { ContinuousNotice() }
            Section {
                if s.lineModeApps.isEmpty {
                    Text("Nenhum app na lista.")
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
                        Text(info.name)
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
                    .help(id)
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
                Text("Apps que andam por linha")
            } footer: {
                Text("Terminais andam por linhas inteiras. Nestes apps, o BetterMouse ajusta o scroll para andar a mesma distância dos outros apps.")
            }

            Section {
                SliderRow(title: "Altura da linha do terminal", value: model.scroll(\.lineModePointsPerLine),
                          range: 6...40, step: 1, low: "Pequena", high: "Grande",
                          format: { "\(Int($0)) pt" },
                          help: "Se o terminal anda mais que os outros apps, aumente. Se anda menos, diminua.")
            }

            ResetSection(title: "Restaurar a lista e a altura…", what: "A lista de apps e a altura da linha",
                         device: model.selectedEntry.name) { model.reset(.lineMode) }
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
                Toggle(isOn: Binding(get: { p.speed != nil }, set: { model.setFixedSpeed($0) })) {
                    Text("Definir a velocidade do cursor")
                    Text("Ligado: o cursor deste aparelho fica sempre nesta velocidade. Desligado: vale a dos Ajustes do Sistema.")
                }
                if p.speed != nil {
                    SliderRow(title: "Velocidade",
                              value: Binding(get: { model.device.pointer.speed ?? 0.5 },
                                             set: { v in model.edit { $0.pointer.speed = v } }),
                              range: 0...1, low: "Lenta", high: "Rápida",
                              format: { "\(Int(($0 * 100).rounded()))%" })
                }
            } header: {
                Text("Velocidade")
            }

            Section {
                Toggle(isOn: model.pointer(\.accelerationEnabled)) {
                    Text("Aceleração do macOS")
                    Text("Ligada: o cursor vai mais longe quando você move a mão rápido (padrão do Mac). Desligada: o mesmo movimento da mão leva sempre à mesma distância.")
                }
                .disabled(p.speed == nil)
            } header: {
                Text("Aceleração")
            } footer: {
                if p.speed == nil {
                    Text("Ligue \"Definir a velocidade do cursor\" para escolher a aceleração. Desligado, o BetterMouse não mexe no cursor deste aparelho.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ResetSection(title: "Restaurar padrões do cursor…", what: "A velocidade e a aceleração",
                         device: model.selectedEntry.name) { model.reset(.pointer) }
        }
    }
}

/// Trackpad e Magic Mouse: a rolagem deles já é suave e passa sem mudança.
private struct ContinuousNotice: View {
    var body: some View {
        Section {
            Label {
                Text("O scroll deste aparelho já é suave, e o BetterMouse não mexe nele. Estes ajustes valem para mouses com scroll e teclados com teclas de scroll.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Botões

private struct ButtonsPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: model.backForward) {
                    Text("Voltar e avançar também no Safari e no Finder")
                    Text("O botão de trás volta para a página ou pasta anterior. O da frente avança.")
                }
            } header: {
                Text("Voltar e avançar")
            } footer: {
                Text("Os apps da Apple (Safari, Finder e outros) não entendem os botões laterais. Ligado, o BetterMouse transforma o botão no gesto de deslizar do trackpad nesses apps. No Chrome e na maioria dos apps, os botões já funcionam sozinhos, com isto ligado ou desligado.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
                    Text("O scroll e o cursor voltam ao normal do macOS até você desligar a pausa.")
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
        if model.isPreview { return "Modo de prévia: o scroll do sistema não muda." }
        if model.permissionOK { return "O BetterMouse recebe o scroll do mouse e os cliques. O scroll suave está ativo." }
        return "Sem ela, o scroll suave não funciona. Ligue o BetterMouse na lista de Acessibilidade. Ele começa sozinho, sem reabrir."
    }

    private var loginNote: String? {
        if !LaunchAtLogin.isAvailable { return "Só funciona com o BetterMouse.app, e não com o programa aberto pelo Terminal." }
        if LaunchAtLogin.needsApproval { return "Falta aprovar em Ajustes do Sistema › Geral › Itens de Início." }
        return nil
    }
}
