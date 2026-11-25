# bettermouse-macos — design

Data: 2026-11-25
Status: rascunho para aprovação do Marco

## 1. Intenção

O Marco usa o LinearMouse 0.11.2 para fazer o mouse e o teclado se comportarem como no Windows. Ele tem 2 problemas com o LinearMouse:

1. **Bug do clique no WhatsApp.** O Marco rola uma conversa e clica. A tela volta para o ponto onde a rolagem começou, e o app descarta o clique. Às vezes isso se repete e "trava" o uso.
2. **Consumo de memória.** O processo do LinearMouse estava aberto havia 20 dias e ocupava 329 MB (`footprint`). Desses, 315 MB eram `MALLOC_SMALL` sujo, o que indica um vazamento.

O Marco quer um programa próprio, feito só para o que ele usa, que gaste o mínimo possível de memória e de processador.

### Causa provável do bug (investigada no código do LinearMouse)

- A rolagem suave do LinearMouse gera eventos `continuous = true` em pixels.
- Com o "bouncing" desligado (`allowsBouncing == false`), o LinearMouse não põe fase nenhuma nesses eventos (`scrollPhase = nil`, `momentumPhase = .none`). Veja `SmoothedScrollingTransformer.swift`, função `phasesFor(_:appliesPhases:)`.
- Nenhum aparelho real gera essa mistura. Um trackpad gera eventos contínuos **com** fase. Uma roda comum gera eventos **não** contínuos.
- O WhatsApp do Mac é um app Catalyst (`UIDeviceFamily` no `Info.plist`). No Catalyst, o UIKit transforma a rolagem num gesto de arrastar (pan). Sem a fase de fim, o gesto fica "aberto". O clique cancela o gesto, a `UIScrollView` volta ao ponto de início, e o clique se perde.
- Essa causa é uma hipótese forte. A primeira etapa do plano deve confirmá-la (ver seção 8).

## 2. Objetivos

1. **Rolagem igual à do Windows**, em todos os apps, sem regras por app:
   - **Direção:** a roda para baixo desce o conteúdo (inverso da "rolagem natural" do macOS). O trackpad continua com a rolagem natural do sistema.
   - **Distância:** cada passo da roda anda sempre a mesma distância. O padrão é 3 linhas, como no Windows.
   - **Animação:** suave, com a curva da rolagem do Chrome/Edge no Windows.
2. **Sem o bug do clique** em apps Catalyst (WhatsApp) nem em outros apps.
3. **Cursor idêntico ao de hoje.** O Marco não pode sentir nenhuma diferença no cursor: mesma sensibilidade, nenhuma aceleração. A única diferença que ele deve sentir é na rolagem. Ver seção 7, "Cursor".
4. **Voltar e avançar em todos os apps** a partir de:
   - botões laterais do mouse (botões 4 e 5);
   - teclas de voltar/avançar do teclado silakka54. Antes elas mandavam teclas de mídia (HID Consumer `0x224`/`0x225`), que o macOS ignora. Em 2026-11-25 o Marco mudou essas teclas no Vial para `KC_BTN4`/`KC_BTN5`. Agora elas mandam os mesmos botões 4 e 5 do mouse e seguem o mesmo caminho. O programa **não** precisa ler teclas de mídia.
5. **Otimizado:**
   - em repouso, sem janela aberta: meta de **até 15 MB** de `phys_footprint`;
   - em repouso: **0 % de CPU** e nenhum timer acordando o processo;
   - a memória não cresce com o tempo (sem vazamento após dias de uso);
   - durante a animação: CPU baixa, só com o timer de quadro ativo.
6. **Ajustes por janela gráfica.** O Marco não quer editar arquivo de texto.

## 3. Não objetivos

- Regras por app (o Terminal e o VS Code passam a rolar como os outros apps).
- Mapeamento livre de botões, rolagem automática, gestos, "focus follows mouse" e outras funções do LinearMouse.
- Mudar o comportamento do trackpad do Mac.
- Suporte a mouses antigos com perfis próprios (RF Dongle, Rapoo `2507-54L`). Um mouse novo deve funcionar com os ajustes padrão.
- Publicação na App Store. O app precisa de permissões que a sandbox não permite.

## 4. Antiobjetivos (falha mesmo que "funcione")

- O programa gasta mais memória do que o LinearMouse em repouso.
- A rolagem anda distâncias diferentes em apps diferentes, ou soma a animação própria de um app (por exemplo, o Chrome) com a nossa.
- Um clique durante a rolagem se perde ou move a tela, em qualquer app.
- O macOS pede de novo as permissões a cada build nova.
- O processo acorda sozinho quando o mouse está parado.

## 5. Restrições

- macOS 26 (Darwin 25.4), Apple Silicon.
- Permissões: **Acessibilidade** (event tap que modifica eventos). O plano não usa mais `IOHIDManager` para ler teclas, então a meta é não pedir "Monitoramento de Entrada". Se o ajuste de velocidade do cursor por aparelho exigir essa permissão, o builder avisa o Marco antes.
- As permissões do macOS (TCC) ficam ligadas à assinatura do app. Uma assinatura ad hoc muda a cada build e faz o sistema pedir as permissões de novo. O build deve usar uma identidade de assinatura estável.
- Aparelhos conectados hoje:
  - Mouse "Rapoo Gaming Device", vendor `0x24ae`, product `0x1416`, serial `2607-54L`. No LinearMouse: velocidade `0.5105`, aceleração `0`.
  - Teclado "silakka54" (Vial/QMK), vendor `0xfeed`, serial `vial:f64c2b3c`. No LinearMouse: velocidade `0.6323`, aceleração `0`, rolagem invertida. O teclado tem teclas de rolagem (mouse keys do QMK) e de cursor.
- Sistema: `com.apple.swipescrolldirection = 1` (rolagem natural ligada).

## 6. Abordagens

| Abordagem | Prós | Contras |
|---|---|---|
| **A. Swift nativo (escolhida)** | Uma linguagem; acesso direto a CGEventTap, IOKit e AppKit; memória baixa; o LinearMouse (MIT) serve de referência no mesmo idioma | Nenhum relevante para este escopo |
| B. Núcleo em Rust + janela em Swift | Memória parecida | 2 linguagens, ponte FFI, ganho quase nulo |
| C. Electron / Tauri | UI rápida de fazer | 50–150 MB só pelo navegador embutido; contra o objetivo principal |

**Escolha do Marco: A**, em 2026-11-25.

### Como gerar a rolagem suave (decidido)

| Forma | Resultado |
|---|---|
| **Gesto de trackpad completo (escolhida)** | Eventos contínuos com fase (`began` → `changed` → `ended`), mais os eventos de gesto que acompanham (o LinearMouse 0.13 já faz isso com `GestureEvent`). O app sabe quando o gesto começa e acaba. Apps não aplicam animação própria, então a distância fica igual em todos. |
| Muitos eventos discretos pequenos | Mais simples, mas o Chrome e o Safari animam eventos discretos por conta própria. A distância e a sensação mudam de app para app. |
| Contínuos sem fase (o que o LinearMouse faz hoje) | Causa o bug. |

**Regra do clique:** quando chega um `mouseDown` (qualquer botão) e há um gesto sintético aberto, o programa:

1. para a animação;
2. envia o evento de fim de gesto (fase `ended`, sem momentum, com o evento de gesto que fecha a série);
3. só então deixa o `mouseDown` seguir.

Isso fecha o gesto antes do clique, então o UIKit não cancela nada.

**Clique no meio da animação (decisão do Claude):** o resto da distância é descartado e a página para onde está. Isso imita um dedo que toca o trackpad e para a inércia. Não pular para o destino, porque o salto moveria o conteúdo sob o cursor logo antes do clique.

**Teclas modificadoras e eixo horizontal (decisão do Claude):**

- Cmd, Ctrl ou Option + roda: o evento passa sem animação e sem fase, só com a direção ajustada. Assim o zoom dos navegadores e o zoom de tela do macOS continuam a funcionar.
- Shift + roda: rolagem horizontal suave, com a mesma regra de distância e de fase.
- Inclinação lateral da roda (se o mouse tiver): passa sem mudança.

**Efeito de mola:** sem mola nas bordas (o Marco já usa assim). O builder deve garantir que o envio de fases não ligue o elastic scrolling do macOS, ou desligá-lo de outra forma.

## 7. Decisões de como (tomadas na conversa)

- **Linguagem:** Swift.
- **Forma do app:** agente sem ícone no Dock (`LSUIElement`), com ícone na barra de menus.
- **Janela de ajustes:** abre pelo ícone da barra de menus. Ao fechar, o app libera a janela e o que puder dela. A memória em repouso conta sem a janela.
- **Tudo é ajustável na janela (pedido do Marco).** Cada comportamento deste documento tem um controle na janela. Nenhum valor fica só no código. A lista mínima:
  - **Rolagem, por aparelho (mouse e teclado têm ajustes separados):**
    - direção (Windows ou natural);
    - distância por passo (em linhas, padrão 3, com o valor em pixels visível);
    - animação ligada ou desligada;
    - duração e forma da curva da animação (padrão: a do Chrome no Windows);
    - Shift + roda vira rolagem horizontal (ligado/desligado);
    - Cmd/Ctrl/Option + roda passa sem animação (ligado/desligado).
  - **Cursor, por aparelho:** velocidade e aceleração (ligada/desligada).
  - **Botões, por aparelho:** voltar/avançar universal (ligado/desligado).
  - **Geral:**
    - abrir junto com o Mac (padrão: ligado, via `SMAppService`);
    - pausar o programa (todos os aparelhos voltam ao padrão do macOS);
    - estado das permissões.
  - Um botão "voltar ao padrão" por seção.
- **Aparelhos novos:** quando um aparelho novo aparece, ele entra na lista da janela com os ajustes padrão.
- **Persistência:** os ajustes ficam salvos pelo app (por exemplo, `UserDefaults`). O Marco não edita arquivo.
- **Cursor (requisito rígido do Marco).** O cursor deve ficar exatamente como está hoje com o LinearMouse. Valores lidos do sistema em 2026-11-25, com o LinearMouse 0.11.2 rodando:

  | Aparelho | `HIDPointerResolution` (16.16) | Em DPI | `HIDMouseAcceleration` | Ajuste no LinearMouse |
  |---|---|---|---|---|
  | Mouse Rapoo `2607-54L` | `4976000` | 75,93 | `0` | velocidade `0.5105`, aceleração `0` |
  | Teclado silakka54 | `4067043` | 62,06 | `0` | velocidade `0.6323`, aceleração `0` |

  - O programa grava esses mesmos valores nos mesmos lugares em que o LinearMouse grava (ver `Device.swift`: `setPointerResolution` e `setPointerAcceleration`).
  - A conversão do controle de velocidade para resolução é a mesma do LinearMouse: `resolução = 1 / (1/1200 + v × (1/40 − 1/1200))`. Com `v = 0.5105`, o resultado é 75,93, igual ao valor lido.
  - **Teste de aceitação:** com o LinearMouse e depois com o programa, ler as 2 propriedades de cada aparelho. Os números devem ser iguais. Depois, o Marco usa o mouse e confirma que não sente diferença.
  - Os ajustes globais do macOS não mudam (`HIDPointerAcceleration` = `45056`, `com.apple.mouse.scaling` = `3`).
- **Voltar/avançar:** a mesma técnica do `UniversalBackForwardTransformer` do LinearMouse: gesto de deslizar para a esquerda/direita em apps que entendem gesto e botão 4/5 nos que entendem botão. Vale para o mouse e para o teclado (botões 4/5 vindos do Vial).
- **Rolagem do teclado (decisão do Claude):** cada passo de roda que o QMK manda conta como 1 passo normal, com a mesma distância, direção e animação da roda do mouse. É o que o Windows faz com cada passo (`WHEEL_DELTA`). Segurar a tecla rola de forma contínua, na cadência do firmware. Se ficar rápido demais, o Marco pode desligar a animação ou mudar a distância por passo do teclado na janela, ou mudar a cadência no Vial.
- **Licença de referência:** o LinearMouse usa licença MIT. Código adaptado dele deve manter o aviso de copyright.

## 8. O que fica para o builder

1. **Confirmar a causa do bug primeiro** (spike): gerar rolagem contínua sem fase e reproduzir o bug no WhatsApp; depois gerar com fase completa + regra do clique e ver o bug sumir. Se o bug continuar, voltar ao Marco antes de seguir.
2. **Curva de animação:** ler no código do Chromium qual curva o Windows usa para a roda (por exemplo `ScrollOffsetAnimationCurve`, com ou sem a curva "impulse") e copiar a duração e a forma.
3. **Distância de "3 linhas" em pixels:** escolher um valor fixo em pixels por passo que dê a mesma distância em todos os apps, e expor esse valor na janela.
4. **Separar mouse de trackpad:** só tratar eventos de roda discretos vindos de mouse e do teclado. Nunca tocar eventos de trackpad. Um evento já gerado pelo próprio programa deve ser marcado e ignorado no tap.
5. **Velocidade do cursor por aparelho:** aplicar ao conectar e reaplicar quando o aparelho reconecta ou o Mac acorda.
6. **Tecnologia da janela:** AppKit ou SwiftUI, a que der menos memória sem janela aberta. Medir as 2 se houver dúvida.
7. **Timer de animação:** usar um timer de quadro (`CADisplayLink`/`CVDisplayLink`) que só existe durante a animação.
8. **Assinatura estável** para as permissões não serem pedidas de novo a cada build. O chaveiro do Marco já tem uma identidade autoassinada válida, "Falai Dev" (criada para o Falaí). Decisão do Claude: usar essa identidade.
9. **Mensagens de permissão:** quando falta uma permissão, a janela mostra qual e abre o painel certo dos Ajustes do Sistema.
10. **Nome:** "BetterMouse" é o nome de um app pago para macOS que já existe. O repositório é privado, então serve por enquanto. Escolher outro nome antes de qualquer publicação.

## 9. Como medir o sucesso

- **Bug:** no WhatsApp, rolar uma conversa e clicar durante e logo depois da animação, 20 vezes. Nenhum clique se perde e a tela nunca volta.
- **Distância:** 1 passo da roda anda a mesma distância no Safari, no Chrome, no WhatsApp, no Finder, no Terminal e no VS Code.
- **Memória:** `footprint -p <pid>` em repouso, sem janela: até 15 MB. Depois de 1 dia de uso, sem crescimento relevante.
- **CPU:** em repouso, 0 % em `top` e nenhum acordar periódico (`powermetrics` ou Instruments).
- **Voltar/avançar:** botões do mouse e teclas do teclado funcionam no Safari, no Chrome, no Finder e no WhatsApp.
- **Cursor:** `HIDPointerResolution` e `HIDMouseAcceleration` iguais aos da tabela da seção 7, e o Marco não sente diferença.
- **Ajustes:** cada comportamento do documento tem um controle na janela.
- **Substituição:** o Marco desliga o LinearMouse e usa só este programa.
