# 09 · O primeiro kernel

Marcar os pontos quentes de um mosaico térmico de 4096×4096 (16,8 milhões de pixels): cada pixel acima de 60 °C vira 1 numa máscara. Cena sintética com uma conexão quente de ~75 °C; 117.789 pixels passam do limiar.

Até aqui, as bibliotecas lançavam o trabalho na GPU por nós. Agora a função que roda na GPU é escrita à mão: um **kernel** (`__global__`), lançado com `<<<blocos, threads_por_bloco>>>`.

```cpp
__global__ void marca_quentes(const float* temp, unsigned char* mascara, int n, float limiar) {
    const int inicio = blockIdx.x * blockDim.x + threadIdx.x;   // índice global da thread
    const int passo = gridDim.x * blockDim.x;                   // total de threads na grade
    for (int i = inicio; i < n; i += passo)
        mascara[i] = temp[i] > limiar ? 1 : 0;
}
```

O laço com o **passo da grade** faz o mesmo kernel funcionar com qualquer configuração: com 1 thread ele percorre tudo; com uma thread por pixel ele roda uma vez só.

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c09
cmake --build build --target c09_profile
```

`c09_resultado`: todas as configurações e o Thrust contam os mesmos 117.789 pixels quentes que a CPU.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`, 20 multiprocessadores), driver 595.112.07, CUDA 13.5.1, Ubuntu 26.04.1. Mediana de eventos CUDA, 3 rodadas.

| Lançamento | Blocos | Threads no total | Tempo |
|---|---|---|---|
| `<<<1, 1>>>` | 1 | 1 | **1.175 a 1.319 ms** |
| `<<<1, 256>>>` | 1 | 256 | 25,6 ms |
| `<<<20, 256>>>` (um bloco por multiprocessador) | 20 | 5.120 | 1,25 ms |
| `<<<65536, 256>>>` (uma thread por pixel) | 65.536 | 16.777.216 | **0,677 ms** |
| `thrust::transform`, para comparar | — | — | 0,680 ms |

- **De 1 thread para uma por pixel: 1.736× a 1.949× mais rápido**, com o mesmo código.
- **Um bloco só não basta:** 256 threads num bloco rodam num único multiprocessador; os outros 19 ficam parados. Com um bloco por multiprocessador, o tempo cai de 25,6 para 1,25 ms.
- **Mais blocos que multiprocessadores ainda ajuda** (1,25 → 0,68 ms): enquanto uns esperam a memória, outros calculam.
- **O kernel à mão empatou com a biblioteca:** 0,677 contra 0,680 ms. Ele lê 4 bytes e escreve 1 por pixel: 124 GB/s úteis, ~95 % do pico teórico (129,9 GB/s). Para uma operação simples como esta, a biblioteca já fazia o melhor possível; escrever o kernel vale a pena quando nenhum algoritmo pronto descreve o problema (capítulos 10 a 12).
