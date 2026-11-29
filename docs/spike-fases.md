# Spike: fases da rolagem

Este spike é descartável. Ele responde a uma pergunta: rolagem "contínua sem fase" causa o bug da tela que volta?

## O que o spike faz

- Abre um event tap de sessão para `scrollWheel` e `leftMouseDown`.
- Troca cada passo discreto da roda por uma animação que copia o fluxo do LinearMouse 0.11.2 (gravado com um gravador só de escuta).
- O movimento agora é o mesmo nos 3 modos: eventos a cada 8 ms, cerca de 110 px por passo, decaimento exponencial com constante de tempo de 120 ms.
- A cauda segue até o delta fixo ficar menor que 0.05. O delta de ponto é o inteiro truncado do fixo. Por isso a cauda tem ponto 0 com fixo fracionário.
- Passos da roda durante a cauda somam à distância que falta.
- Os eventos próprios levam `eventSourceUserData = 0x424D` e o tap os ignora.
- `nophase`: `continuous = 1`, sem `scrollPhase`, sem `momentumPhase`. O clique NÃO para o fluxo. Cópia fiel do LinearMouse. Esperado: o bug volta.
- `phased`: `began`, `changed` e `ended`. Em qualquer clique com a animação viva, o spike para a animação, envia `ended` com delta 0 e só depois devolve o clique. Esperado: sem bug.
- `phased-noclick`: com fases, mas o clique NÃO para nem encerra nada. Isola se as fases bastam ou se a regra do clique é necessária.
- Eventos de gesto auxiliares (companion) NÃO foram implementados.
- Auxílio de depuração: no máximo 1 vez por segundo, o spike imprime o delta de linha Y do passo da roda e `isDirectionInvertedFromDevice`.

## Rodada 1

Os dois modos antigos (`nophase` e `phased`) não mostraram bug. O spike antigo parava a animação após 150 ms e não copiava o LinearMouse.

## Antes de começar

1. Feche o LinearMouse: ícone na barra de menus, depois Quit.
2. Abra o Terminal. Não use `sudo`.
3. Se o spike disser que não abriu o tap, dê Acessibilidade ao Terminal (Ajustes, Privacidade e Segurança, Acessibilidade). Rode de novo.

## Comandos

Compile uma vez:

```
cd ~/Desktop/things/bettermouse-macos
swift build --product spike-phases
```

Rode os 3 modos, um de cada vez (padrão: 120 s; mude com `--seconds N`):

```
.build/debug/spike-phases --mode nophase --seconds 120
.build/debug/spike-phases --mode phased --seconds 120
.build/debug/spike-phases --mode phased-noclick --seconds 120
```

Ctrl+C encerra o spike.

## Procedimento (20 cliques no WhatsApp)

Faça o procedimento uma vez para cada um dos 3 modos.

1. Rode o spike no modo desejado.
2. Abra o WhatsApp numa conversa longa.
3. Role a roda do mouse.
4. Durante a animação da rolagem, clique numa mensagem.
5. Repita os passos 3 e 4 até somar 20 cliques.
6. Conte quantas vezes a tela voltou para trás.
7. Conte quantos cliques se perderam (o clique não abriu a mensagem).
8. Anote outros efeitos, como mola nas bordas (início e fim da conversa).
9. Encerre o spike com Ctrl+C.

## O que olhar na saída do terminal

- `lineDeltaY`: o sinal mostra a direção do passo da roda.
- `isDirectionInvertedFromDevice`: mostra se a rolagem natural está ativa. As próximas tarefas usam esse valor.

## Depois do teste

1. Confirme que o spike parou (`pgrep spike-phases` não mostra nada).
2. Abra o LinearMouse de novo.
3. Se `phased` não zerar o bug, pare e fale com o Marco. Se aparecer mola nas bordas em `phased`, anote: a Tarefa 5 trata disso.

## Resultados

| modo | vezes que a tela voltou | cliques perdidos | observações |
|------|-------------------------|------------------|-------------|
| nophase |  |  |  |
| phased |  |  |  |
| phased-noclick |  |  |  |

## Mola nas bordas

Achado da Tarefa 5, lendo o código do LinearMouse (`SmoothedScrollingTransformer.swift`).

- A opção "Allow scroll bouncing" do LinearMouse (`bouncing`, `allowsBouncing`) liga ou desliga as fases.
- Com `bouncing = false`, `allowsBouncingForConfiguredAxes()` devolve `false`. Então `phasesFor(_, appliesPhases: false)` devolve `(nil, .none)`.
- Ou seja, o LinearMouse tira a mola tirando as fases. É exatamente a rolagem contínua sem fase, a causa do bug do WhatsApp.
- Não existe campo ou flag no código dele que tire a mola e mantenha began/changed/ended.
- Os eventos de gesto que acompanham a rolagem também não trazem controle de mola.
- Decisão: o emissor NÃO implementa supressão. Mantém as fases sempre (ruling R11: fases são obrigatórias).
- Pendente: verificar na Tarefa 6 (teste real) se a mola aparece nas bordas. Se aparecer, o spec aceita a mola como custo da correção, ou a Tarefa 6 testa alternativas (por exemplo, `ended` mais cedo perto da borda).
