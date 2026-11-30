<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Ícone do BetterMouse">
</p>

<h1 align="center">BetterMouse</h1>

<p align="center">
  A rolagem do Windows no seu Mac: suave, previsível e com a mesma distância em todos os apps.<br>
  Leve, gratuito e de código aberto.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Baixar para macOS</b></a> ·
  <a href="https://marcofilho1.github.io/bettermouse-macos/">Site</a> ·
  <a href="#instalar">Instalar</a> ·
  <a href="#compilar-a-partir-do-código">Compilar</a> ·
  <a href="#english">English</a>
</p>

<p align="center">
  <img src="docs/images/rolagem.png" width="720" alt="Janela de ajustes do BetterMouse, página Rolagem, com os estilos e a prévia">
</p>

---

## Por que existe

O macOS foi feito para o trackpad. Com um mouse comum, a roda pula de forma seca, cada app rola uma distância diferente e o cursor acelera de um jeito difícil de controlar. Os apps que corrigem isso podem trazer outros problemas: em alguns, um clique logo depois de rolar faz a conversa voltar para cima e o clique se perde.

O BetterMouse resolve isso, e só isso, sem gastar bateria.

## O que ele faz

- **Rolagem suave**: cada passo da roda desliza, com o mesmo movimento em todos os apps. Escolha entre 4 estilos: Suave, Bem suave, Windows e Sem animação.
- **Mesma distância em todo lugar**: um passo da roda anda as mesmas linhas no Chrome, no Finder e também no Terminal, que rola por linhas inteiras.
- **Clique nunca perdido**: cada clique fecha a rolagem antes de chegar ao app. A página não volta para trás e o clique vale na hora.
- **Direção do Windows**: a roda para baixo desce a página, sem mudar a rolagem natural do trackpad.
- **Cursor com velocidade fixa**: velocidade escolhida para cada aparelho, com ou sem a aceleração do macOS.
- **Voltar e avançar em todo app**: os botões laterais do mouse também funcionam no Safari, no Finder e em outros apps da Apple.
- **Ajustes para cada aparelho**: o mouse e um teclado com teclas de rolagem têm ajustes separados. As mudanças valem na hora, com uma prévia ao vivo.

<p align="center">
  <img src="docs/images/ajuste-fino.png" width="360" alt="Ajuste fino da rolagem">
  <img src="docs/images/terminais.png" width="360" alt="Lista de apps que rolam por linha">
</p>

## Requisitos

- macOS 14 (Sonoma) ou mais novo.
- Mac com Apple Silicon ou Intel.
- Um mouse com roda. O trackpad e o Magic Mouse continuam como estão.

## Instalar

1. Baixe o arquivo `BetterMouse.zip` na página de [Releases](../../releases/latest).
2. Abra o zip e arraste o **BetterMouse** para a pasta **Aplicativos**.
3. Abra o BetterMouse.

> **Na primeira vez, o macOS bloqueia o app.** O BetterMouse não tem a assinatura paga da Apple (notarização). Por isso, o macOS mostra "não foi possível verificar". Para liberar:
>
> 1. Feche o aviso.
> 2. Abra **Ajustes do Sistema › Privacidade e Segurança**.
> 3. Role até a mensagem sobre o BetterMouse e clique em **Abrir Mesmo Assim**.
> 4. Confirme com a sua senha.
>
> O código está todo aqui. Se preferir, [compile você mesmo](#compilar-a-partir-do-código).

### Dar a permissão de Acessibilidade

O BetterMouse precisa da permissão de **Acessibilidade** para receber os eventos da roda e dos botões. Na primeira vez, a janela de ajustes abre na página **Geral** com um botão para isso.

1. Clique em **Abrir Ajustes do Sistema…**.
2. Ligue o **BetterMouse** na lista da Acessibilidade.

O app começa a funcionar sozinho, sem reiniciar. O ícone de setas aparece na barra de menus.

## Usar

Clique no ícone de setas na barra de menus:

- **Abrir ajustes…**: escolha o aparelho no topo da barra lateral e ajuste cada página.
  - **Rolagem**: estilo, distância de cada passo, direção e ajuste fino.
  - **Terminais**: apps que rolam por linha inteira, como o Terminal. A distância fica igual à dos outros apps.
  - **Cursor**: velocidade fixa e aceleração.
  - **Botões**: voltar e avançar nos apps da Apple.
  - **Geral**: permissão, pausa e abrir ao ligar o Mac.
- **Pausar**: devolve tudo ao padrão do macOS até você retomar.

## Privacidade e desempenho

- **Sem rede**: o app não faz nenhuma conexão. Ele não coleta nenhum dado.
- **Só mouse**: o app recebe só os eventos da roda e dos botões do mouse. Ele não pede ao macOS as teclas que você digita, nem em teclados que também têm um mouse.
- **Leve**: cerca de 20 MB de memória e 0% de CPU em repouso. A animação só roda enquanto a página rola.
- **Reversível**: ao sair, pausar ou fechar com `kill`, o app devolve a velocidade original do cursor. Se o app parar de repente, ele guarda a velocidade original e a devolve na próxima vez que você sair ou pausar. Desconectar o mouse ou reiniciar o Mac também devolve o padrão do macOS.

## Desinstalar

1. Se você ligou **Abrir ao ligar o Mac**, desligue essa opção em **Abrir ajustes… › Geral**.
2. Clique no ícone de setas e escolha **Sair**. O cursor volta à velocidade original.
3. Apague o **BetterMouse** da pasta Aplicativos.
4. Em **Ajustes do Sistema › Privacidade e Segurança › Acessibilidade**, selecione o BetterMouse e clique em **–**.
5. Opcional: para apagar os ajustes, execute no Terminal:

   ```sh
   defaults delete dev.marcofilho.bettermouse
   ```

## Compilar a partir do código

Você não precisa do Xcode. As Command Line Tools bastam (Swift 6).

```sh
xcode-select --install          # se ainda não tiver as Command Line Tools
git clone https://github.com/MarcoFilho1/bettermouse-macos.git
cd bettermouse-macos
scripts/test.sh                 # testes
scripts/build-app.sh            # gera build/BetterMouse.app
open build/BetterMouse.app
```

- `scripts/build-app.sh --universal` gera o app para Apple Silicon e Intel. `scripts/release.sh` gera o zip da página de Releases.
- Sem um certificado, o script usa a assinatura ad hoc (`-`). Escolha outro certificado com `SIGN_IDENTITY="Seu certificado" scripts/build-app.sh`.

> **CUIDADO:** com a assinatura ad hoc, cada compilação nova é um app diferente para o macOS. A chave da Acessibilidade continua ligada, mas não vale mais. Depois de compilar de novo, remova o BetterMouse da lista da Acessibilidade com **–** e adicione-o outra vez.

### Como funciona

- Um *event tap* de sessão recebe os eventos da roda e dos botões do mouse.
- Cada passo da roda vira um destino. Um animador de dois filtros em série (o estilo Suave) ou a curva de rolagem do Chromium no Windows (o estilo Windows) leva a página até lá, quadro a quadro, com um `CADisplayLink` que só existe durante a animação.
- Os eventos saem com as fases de gesto (`began`, `changed`, `ended`), como os do trackpad. Todo clique envia o `ended` antes de seguir. Isso evita a página voltar e o clique perdido.
- Nos apps da lista de terminais, o app só envia eventos de linhas inteiras, para a distância ficar igual.
- A velocidade do cursor usa as propriedades HID do aparelho (`HIDPointerResolution` e a aceleração), com os mesmos valores do LinearMouse.

## Limitações

- O app não tem a notarização da Apple. Veja [Instalar](#instalar).
- A interface está só em português.
- Jogos, máquinas virtuais e telas remotas que leem a roda por linhas podem rolar demais. Use **Pausar** nesses casos.
- O trackpad e o Magic Mouse não mudam. A rolagem deles já é suave.

## Créditos e licença

O BetterMouse usa a licença [MIT](LICENSE).

- Partes da emissão de eventos e do ajuste do cursor vêm do [LinearMouse](https://github.com/linearmouse/linearmouse) (MIT).
- O estilo Windows reproduz a curva de rolagem do [Chromium](https://chromium.googlesource.com/chromium/src) (BSD-3).
- As declarações de IOKit vêm do WebKit (BSD-2).

Os textos completos estão em [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

O nome BetterMouse não tem relação com outros produtos de nome parecido.

---

## English

**BetterMouse** brings Windows-style wheel scrolling to the Mac. Scrolling is smooth, with the same distance in every app, Terminal included. A click right after scrolling never gets lost. You can set a fixed cursor speed for each device, and the back/forward side buttons also work in Safari and Finder. It's a small menu bar app: no network, about 20 MB of memory, 0% CPU when idle. MIT licensed.

- **Download:** get the zip from [Releases](../../releases/latest) and move the app to Applications. The app is not notarized, so the first time, open **System Settings › Privacy & Security** and click **Open Anyway**. Then turn on BetterMouse under **Accessibility**.
- **Build:** run `scripts/build-app.sh`. It needs only the Command Line Tools (Swift 6), not Xcode.
- **Requirements:** macOS 14 or newer, on Apple Silicon or Intel.
- **Language:** the interface is in Brazilian Portuguese.
