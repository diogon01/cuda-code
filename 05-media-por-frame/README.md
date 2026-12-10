# 05 · A média de cada frame, e o laço serial escondido

Lote de 64 frames térmicos de 640×512. Para cada frame, a temperatura média: serve para acompanhar a deriva da cena entre passadas, como o sol esquentando a estrutura. É uma **soma por segmento**: 64 segmentos de 327.680 pixels.

| Versão | Como faz | Quem trabalha em paralelo |
|---|---|---|
| `serial_no_paralelo` | `tabulate` sobre os 64 frames; cada thread soma o frame inteiro num laço `for` | só 64 threads; cada uma lê 327.680 pixels em sequência |
| `reduce_by_key` | chave = número do frame, guardada num vetor com uma chave por pixel | todos os pixels, mas lê as chaves além das temperaturas |
| `cub_tamanho_fixo` | `cub::DeviceSegmentedReduce::Sum` com tamanho de segmento fixo | todos os pixels, sem chave nenhuma |

Cena sintética: a cena esquenta +0,05 °C por frame, com gradiente na imagem e um componente a 70 °C que cresce a cada frame. A média vai de 21,9615 °C (frame 0) a 25,8170 °C (frame 63).

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build && cmake --build build
ctest --test-dir build -V -R c05
cmake --build build --target c05_profile     # Nsight Systems
```

`c05_resultado`: as três versões calculam as 64 médias sem erro de CUDA. O erro contra a soma em `double` fica abaixo de 0,01 °C nas versões paralelas e abaixo de 1 °C na serial.

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1 (nvcc V13.5.79, CCCL 3.5.0), Ubuntu 26.04.1. Tempo é a mediana de 10 execuções depois de uma de aquecimento (eventos CUDA), em 5 rodadas.

**Pico teórico de banda:** 129,9 GB/s, calculado como 2 × clock de memória × largura do barramento ÷ 8, com os valores que a própria placa informa (`cudaDevAttrMemoryClockRate` = 5.411.000 kHz, `cudaDevAttrGlobalMemoryBusWidth` = 96 bits). **Banda útil** = bytes de temperatura lidos (83,9 MB) ÷ tempo; não conta as chaves.

| Versão | Tempo | Banda útil | % do pico | Erro máx. da média |
|---|---|---|---|---|
| `serial_no_paralelo` | 17,8 a 19,9 ms | 4,2 a 4,7 GB/s | 3,2 a 3,6 % | 6,0e-04 °C |
| `reduce_by_key` | 1,44 a 1,46 ms | ~58 GB/s | ~45 % | ~6e-06 °C |
| `cub_tamanho_fixo` | 0,67 ms | ~125 GB/s | **~96 %** | 3,7e-06 °C |

- **O laço serial escondido:** a versão `serial_no_paralelo` roda na GPU, mas só 64 threads trabalham, e cada uma percorre o seu frame em sequência. Usa 3,6 % da banda. A CUB, com todos os pixels em paralelo, chega a 96 %: de 26× a 30× mais rápida.
- **Ler a chave custa:** o `reduce_by_key` lê uma chave `int` por pixel além da temperatura, o dobro de bytes. Ficou em ~45 % de banda útil, 2,1× mais lento que a CUB, que não lê chave nenhuma.
- **O laço serial também erra mais:** somar 327.680 `float` em sequência acumula arredondamento. O erro da média ficou ~160× maior que o da CUB (6,0e-04 contra 3,7e-06 °C), porque a soma em árvore das versões paralelas junta números de tamanho parecido.
