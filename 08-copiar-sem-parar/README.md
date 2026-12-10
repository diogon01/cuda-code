# 08 · Copiar sem parar a GPU

Continuação do capítulo 07. A GPU aplica 30 passos de suavização por frame num mosaico térmico de 4096×4096 (64 MiB), e a CPU grava o frame anterior no registro da missão. São 8 frames. No capítulo 07, a cópia GPU → CPU (~11 ms) ainda parava o programa. Aqui tentamos fazer a cópia andar **junto** com o cálculo.

| Versão | Cópia GPU → CPU | Memória do lado da CPU |
|---|---|---|
| `cap07` | `cudaMemcpy`, síncrona, antes de lançar o cálculo | paginável (`thrust::host_vector`) |
| `streams_paginavel` | duas filas (*streams*): foto do estado num buffer da GPU, `cudaMemcpyAsync` na fila de cópia, cálculo na fila de cálculo | **paginável** (`thrust::host_vector`) |
| `streams_fixada` | as mesmas duas filas | **fixada** (`thrust::universal_host_pinned_vector`) |

A "foto" (cópia GPU → GPU do estado para um buffer) deixa a fila de cálculo mudar o estado enquanto a fila de cópia leva a foto para a CPU.

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c08
cmake --build build --target c08_profile     # linha do tempo: cópia e kernels nas duas filas
```

`c08_resultado`: as três versões chegam ao mesmo valor final, bit a bit.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1, Nsight Systems 2026.5.2, Ubuntu 26.04.1. Link PCIe da placa: Gen4 ×4 (máximo informado pelo `nvidia-smi`). Gravação sem `fsync`. 5 rodadas.

| Versão | Total (8 frames) | CPU presa na chamada de cópia | Cópia durante o cálculo (Nsight) |
|---|---|---|---|
| `cap07` | 392 a 416 ms | 10,3 a 10,9 ms | 0 % |
| `streams_paginavel` | 400 a 443 ms | **10,3 a 11,0 ms** | **0 %** |
| `streams_fixada` | **322 a 346 ms** | **0,004 a 0,005 ms** | **100 %** |

| | |
|---|---|
| Ganho `streams_fixada` × `cap07` | **1,20× a 1,27×** |
| Ganho `streams_paginavel` × `cap07` | 0,94× a 1,01× (nenhum) |
| Banda da cópia, memória paginável | 6,1 a 6,5 GB/s |
| Banda da cópia, memória fixada | 6,5 a 6,8 GB/s |

"Cópia durante o cálculo" é a fração do tempo das cópias GPU → CPU de 64 MiB que coincidiu com algum *kernel* na linha do tempo do Nsight Systems (exportada para SQLite).

- **Duas filas não bastam:** com memória paginável, o `cudaMemcpyAsync` segurou a CPU pelos mesmos ~10 ms da cópia síncrona, e a linha do tempo não mostrou nenhuma sobreposição. O nome diz "Async", mas a GPU só copia direto de memória que o sistema operacional não pode mover. Com memória paginável, o driver passa os dados por um buffer fixado intermediário, em pedaços, e a chamada só volta no fim.
- **Com memória fixada, a cópia vira de verdade assíncrona:** a chamada volta em 5 microssegundos, e 100 % da cópia acontece enquanto a GPU calcula.
- **A memória fixada não deixou a cópia mais rápida aqui:** 6,5 contra 6,7 GB/s. O limite é o barramento PCIe ×4 do notebook. O ganho de 1,2× veio de esconder a cópia, não de acelerá-la.
- **O teto:** por frame, a GPU calcula ~40 ms; cópia (~10 ms) + gravação (~19 ms) cabem dentro disso. O total foi de ~51 ms por frame (cópia + o maior entre gravar e calcular) para ~41 ms (só o cálculo).
- **Cuidado:** memória fixada é memória que o sistema operacional não pode mandar para o disco. Fixar demais tira RAM do resto do sistema; use para os buffers de transferência, não para tudo.
