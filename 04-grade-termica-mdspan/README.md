# 04 · A grade térmica com `mdspan`

Um lote de frames térmicos é uma grade 3D: (frame, linha, coluna). Na memória, ele é um vetor 1D. Há duas formas de indexar:

```cpp
in[(f * altura + l) * largura + c]   // índice achatado à mão
in(f, l, c)                          // cuda::std::mdspan
```

A pergunta do capítulo: **a legibilidade do `mdspan` custa alguma coisa?**

O exemplo é um filtro de média 3×3, que tira o ruído do sensor, sobre 64 frames de 512×640 (20.971.520 pixels). Os frames são sintéticos: fundo de ~20 °C, um componente a 65 °C e ruído determinístico de ±0,4 °C. Três versões do mesmo filtro:

| Versão | Índice |
|---|---|
| `manual` | conta achatada à mão, com as dimensões como constantes |
| `mdspan` dinâmico | `mdspan<const float, dextents<int, 3>>`: dimensões lidas em tempo de execução (o caso comum, quando o tamanho vem da câmera) |
| `mdspan` fixo | `mdspan<const float, extents<int, 64, 512, 640>>`: as mesmas dimensões fixadas na compilação |

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c04
cmake --build build --target c04_profile     # Nsight Systems
```

- `c04_resultado`: as três saídas são idênticas bit a bit, e o filtro reduz o ruído.
- `c04_sass`: conta as instruções de máquina dos três kernels e confere que o `mdspan` fixo fica a até 5 % do manual.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1 (nvcc V13.5.79, CCCL 3.5.0), Ubuntu 26.04.1. Tempo é a mediana de 20 execuções depois de uma de aquecimento (eventos CUDA), em 5 rodadas do programa.

| Versão | Instruções SASS do kernel | Tempo (mediana) | Tempo ÷ manual |
|---|---|---|---|
| `manual` | 880 | 1,532 a 1,538 ms | 1 |
| `mdspan` fixo | 888 | 1,533 a 1,534 ms | 0,997 a 1,001 |
| `mdspan` dinâmico | 1.952 | 1,469 a 1,474 ms | 0,957 a 0,961 |

- **Saída:** as três versões dão o mesmo resultado bit a bit em todos os 20.971.520 pixels. Dentro do componente, o desvio máximo para 65 °C caiu de 0,4000 °C (bruto) para 0,1000 °C (filtrado).
- **`mdspan` fixo contra manual:** 888 contra 880 instruções e o mesmo tempo. Com as mesmas informações que a versão manual, o `mdspan` não custou nada.
- **`mdspan` dinâmico:** gerou 2,2× mais instruções (1.952), quase todas de aritmética inteira (545 `IMAD` contra 161), porque precisa dividir por dimensões que só conhece em tempo de execução. **Mesmo assim, não ficou mais lento: ficou cerca de 4 % mais rápido**, de forma estável nas 5 rodadas. O kernel lê 100 vezes da memória nas três versões, e as instruções a mais ficaram escondidas atrás da espera pela memória (a lição do cap. 03). **Não verificamos o motivo dos 4 % a menos**: fica para o capítulo de Nsight Compute.
