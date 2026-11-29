# Curva de rolagem do Chromium (roda no Windows)

Fontes lidas em 2026-11-25 (ramo `main` do Chromium):

- [`cc/animation/scroll_offset_animation_curve.cc`](https://chromium.googlesource.com/chromium/src/+/main/cc/animation/scroll_offset_animation_curve.cc)
- [`cc/animation/scroll_offset_animation_curve_factory.cc`](https://chromium.googlesource.com/chromium/src/+/main/cc/animation/scroll_offset_animation_curve_factory.cc)
- [`ui/events/blink/web_input_event_builders_win.cc`](https://chromium.googlesource.com/chromium/src/+/main/ui/events/blink/web_input_event_builders_win.cc)

## Fatos confirmados

- **Curva:** a roda usa `ScrollType::kMouseWheel`, que o factory liga a ease-in-out com `DurationBehavior::kInverseDelta`.
- **Bezier:** `cubic-bezier(0.42, 0, 0.58, 1)` (`kEaseInOutControlPoints`).
- **Duração (regra por distância):** em frames de 1/60 s. Distância ≤ 120 px: 12 frames (200 ms). Entre 120 e 480 px: cai linear. Distância ≥ 480 px: 6 frames (100 ms).
- **Distância por passo:** `kScrollbarPixelsPerLine = 100/3` px por linha, vezes 3 linhas por passo (padrão do Windows) = **100 px por passo**.
- **Novo passo durante a animação:** o Chromium cria novo trecho da posição atual até o novo destino (`UpdateTarget`) e preserva a velocidade ajustando a inclinação inicial da bezier.

## Não confirmado

- A flag de "impulse" (rolagem por impulso): `ui/base/ui_base_features.cc` e `cc/base/features.cc` não trazem essa flag nesta versão. O comentário em `scroll_offset_animation_curve.cc` só a cita. Escolha: não implementar impulso.

## Escolhas do BetterMouse

- `ScrollSettings.pixelsPerLine = 100/3` e `linesPerStep = 3` (100 px por passo).
- `ScrollSettings.durationMs = 200` é a duração configurada para distância curta (≤ 120 px). `ChromiumWindowsCurve.durationFactor(forDistance:)` multiplica esse valor por 1,0 (≤ 120 px) até 0,5 (≥ 480 px). Assim o padrão reproduz 12 → 6 frames. `LinearCurve` usa o valor sem fator.
- Novo passo durante a animação (port de `UpdateTarget`, `EaseInOutWithInitialSlope`, `CalculateVelocity` e `VelocityBasedDurationBound`, no mesmo `.cc`): o novo trecho parte da posição atual. A velocidade atual v (px/ms) vira a inclinação inicial da nova bezier: primeiro ponto `(0.42, 0.42 * slope)` com `slope = v * novaDuração / novaDistância` (limitado a ±1000). A nova duração é `min(regra de distância, 2,5 * novaDistância / v)`; se v for ~0 ou oposta ao novo destino, vale só a regra de distância. A soma exata continua: o último frame entrega o resto até o destino.
- O `ScrollAnimator` não conhece a curva: pergunta o fator à `ScrollCurve`.
