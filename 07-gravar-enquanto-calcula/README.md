# 07 · Gravar enquanto a GPU calcula

Pipeline de inspeção: a cada frame, a GPU aplica 12 passos de um filtro de suavização (média 3×3) num mosaico térmico de 4096×4096 (64 MiB), e a CPU grava em disco o resultado anterior, que é o registro da missão. São 8 frames.

| Versão | Chamada da GPU | O que a CPU faz enquanto a GPU calcula |
|---|---|---|
| `sincrona` | `thrust::tabulate`: só volta quando a GPU termina | nada: grava, depois espera a GPU, depois grava... |
| `sobreposta` | `cub::DeviceTransform::Transform`: enfileira o trabalho e volta na hora | grava o frame anterior; só depois chama `cudaDeviceSynchronize()` |

A ordem na versão sobreposta importa: primeiro a cópia GPU → CPU (síncrona), depois os passos são lançados na GPU, depois a CPU grava a **cópia**. A GPU escreve num buffer, e a CPU lê outro.

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c07
cmake --build build --target c07_profile     # nsys com faixas NVTX: "CPU grava frame", "lanca passos", "espera a GPU"
```

`c07_resultado`: as duas versões chegam ao mesmo valor final, bit a bit. Os arquivos gravados são apagados logo depois de cada gravação.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1, Nsight Systems 2026.5.2, Ubuntu 26.04.1, SSD NVMe. A gravação usa `fwrite` sem `fsync`: mede o caminho até o cache do sistema operacional, não a escrita física no SSD. Valores de 5 rodadas.

**A mentira do cronômetro** (um passo do filtro, relógio da CPU):

| Chamada | Tempo que a CPU vê |
|---|---|
| CUB, sem esperar | **0,002 a 0,007 ms** |
| CUB + `cudaDeviceSynchronize()` | 1,24 a 1,44 ms |
| Thrust `tabulate` | 1,27 a 1,36 ms |

A CUB volta antes de a GPU começar a trabalhar. Sem sincronizar, o cronômetro mede o lançamento, não o cálculo.

**O pipeline** (por frame, medianas):

| Etapa | Tempo |
|---|---|
| Cópia GPU → CPU (64 MiB) | 11,1 a 11,4 ms |
| Gravação no disco (CPU) | 18,7 a 21,1 ms |
| 12 passos na GPU | 16,9 a 17,4 ms |

| | Total (8 frames) |
|---|---|
| `sincrona` | 374 a 393 ms |
| `sobreposta` | 241 a 301 ms |
| **Ganho** | **1,28× a 1,64×** (4 de 5 rodadas entre 1,49× e 1,64×) |
| Ganho máximo esperado | 1,54× a 1,58× |

- **O teto do ganho:** sobrepor esconde a menor das duas tarefas paralelas. Aqui, os 17 ms da GPU cabem dentro dos ~19 ms da gravação. O total por frame cai de cópia + gravação + GPU (~47 ms) para cópia + gravação (~30 ms).
- **O Nsight Systems confirma:** lançar os 12 passos levou ~0,13 ms de CPU. Depois da gravação, a espera pela GPU (`cudaDeviceSynchronize`) levou ~0,03 ms, ou seja, a GPU já tinha terminado.
- **A cópia não foi escondida:** os 11 ms da cópia GPU → CPU continuam parando o programa. Fazer a cópia andar junto com o cálculo é assunto dos próximos capítulos (streams e memória fixada).
- A rodada de 1,28× teve uma gravação mais lenta (o cache de disco do sistema operacional varia). Por isso o registro dá a faixa, não um número só.
