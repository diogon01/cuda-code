# 06 · Onde os dados moram

Laço típico de inspeção: a GPU processa o frame térmico várias vezes (um filtro de média 3×3 por passo) e, de tempos em tempos, a CPU lê o resultado para a telemetria (aqui, achar o pixel mais quente). Mosaico de 4096×4096 pixels, 64 MiB por buffer. A CPU lê 3 vezes, com 3 passos da GPU depois de cada leitura.

| Versão | Memória | Movimento de dados |
|---|---|---|
| `universal` | `thrust::universal_vector`: um vetor visível nos dois espaços de memória | **implícito**: as páginas migram sozinhas para quem as acessa, nos dois sentidos |
| `explicito` | `thrust::device_vector` para a GPU, `thrust::host_vector` para a CPU | **explícito**: um `thrust::copy` GPU → CPU antes de cada leitura, e só nesse sentido |

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c06
cmake --build build --target c06_profile     # nsys com as faltas de página da memória unificada
```

`c06_resultado`: as duas versões fazem as mesmas contas, e o máximo lido pela CPU é igual nas duas (80,0000 °C).

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1, Nsight Systems 2026.5.2, Ubuntu 26.04.1, notebook com 15 GB de RAM. Valores das 5 rodadas (mediana dentro de cada rodada).

| Medida | `universal` | `explicito` |
|---|---|---|
| Passo da GPU, normal | 1,26 a 1,35 ms | 1,26 a 1,32 ms |
| **Primeiro passo da GPU depois de a CPU ler** | **15,5 a 17,2 ms** | **1,35 a 1,44 ms** |
| Razão (depois da leitura ÷ normal) | **11,6× a 13,3×** | 1,02× a 1,13× |
| Leitura da CPU (com a cópia, na explícita) | 37,1 a 47,9 ms | 28,6 a 29,8 ms |
| Cópia GPU → CPU (64 MiB) | — | 10,4 a 11,5 ms (5,8 a 6,5 GB/s) |

**O que o Nsight Systems mostrou** (`c06_profile`, uma rodada completa das duas versões):

| | Versão `universal` | Versão `explicito` |
|---|---|---|
| GPU → CPU | 201,3 MB em 1.152 migrações de página | 201,3 MB em 3 cópias de 67,1 MB |
| CPU → GPU | **201,3 MB em 7.734 migrações de página** | nada |
| Faltas de página | 576 na CPU, 8.636 na GPU | — |

- **A volta desnecessária:** a CPU só **leu** o frame, mas a memória unificada não sabe disso. Na leitura, as páginas migraram para a CPU, e no passo seguinte a GPU teve de buscá-las de volta, página por página (8.636 faltas de página na GPU). É esse retorno que deixa o primeiro passo 12× mais lento.
- **Na versão explícita, o programador sabe o que a máquina não sabe:** a CPU só lê, então basta copiar num sentido. Os dados nunca saem da GPU, e o passo seguinte roda na velocidade normal.
- **A cópia explícita não é de graça:** 64 MiB em ~11 ms (~6 GB/s) pelo barramento PCIe. O `host_vector` usa memória paginável, e o curso mostra na parte 2 como a memória *pinned* muda essa conta.
