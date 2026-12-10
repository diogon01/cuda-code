# 03 · A maior mudança entre dois frames, sem vetor no meio

Pergunta de inspeção: **entre a passada anterior e a atual, qual pixel mudou mais de temperatura?** Um componente que esquenta de repente aparece aí.

```
max_mudanca = max |atual[i] - anterior[i]|
```

O mesmo cálculo em três versões:

| Versão | Como faz | Tráfego de memória |
|---|---|---|
| `ingenua` | `transform` grava `|a-b|` num vetor novo, alocado a cada chamada; `reduce` relê esse vetor | lê a e b, grava e relê a diferença: **4n** |
| `ingenua_buffer` | igual, reaproveitando o vetor do meio (sem alocar) | **4n** |
| `fundida` | `transform_reduce` sobre um `zip_iterator` de (a, b): calcula `|a-b|` e já compara, sem gravar nada | só lê a e b: **2n** |

Dados: lote sintético de 64 frames de 640×512 (20.971.520 pixels, 80 MiB por buffer). O fundo varia no máximo 0,25 °C entre as passadas, e um componente de 32×32 pixels no frame 37 esquenta 12,5 °C. A mudança máxima esperada é **12,75 °C**: o salto mais a oscilação do fundo. Os frames nascem na GPU (`thrust::tabulate` com `thrust::device`), para a medição não incluir cópia da CPU.

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c03
cmake --build build --target c03_profile     # Nsight Systems
```

`c03_resultado`: as três versões dão exatamente o mesmo máximo, 12,7500 °C, e nenhum erro de CUDA.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`, memória a 5411 MHz), driver 595.112.07, CUDA 13.5.1 (nvcc V13.5.79, CCCL 3.5.0), Ubuntu 26.04.1. Tempo é a mediana de 20 execuções depois de uma de aquecimento, medida com eventos CUDA. Foram 5 rodadas do programa.

| Versão | Máximo | Tempo (mediana) | GB/s efetivos |
|---|---|---|---|
| `ingenua` | 12,7500 °C | 10,0 a 14,1 ms | 24 a 34 |
| `ingenua_buffer` | 12,7500 °C | 2,83 a 2,86 ms | ~118 |
| `fundida` | 12,7500 °C | 1,42 a 1,43 ms | ~118 |

- **Fundida contra a ingênua com buffer: 2,00× em todas as rodadas** (de 1,99× a 2,01×). As duas atingem os mesmos ~118 GB/s, então o tempo é ditado pela memória, não pela conta. Cortar o tráfego pela metade (4n → 2n) cortou o tempo pela metade.
- **Fundida contra a ingênua que aloca: de 7,1× a 9,9×.** A diferença além dos 2× é o custo de alocar e liberar 80 MiB a cada chamada. Esse custo varia entre rodadas, o tempo do cálculo não.
- "GB/s efetivos" é o tráfego esperado (4n ou 2n floats) dividido pelo tempo. Não é medição de contador de hardware.
