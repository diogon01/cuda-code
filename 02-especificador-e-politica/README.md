# 02 · O especificador e a política

**O especificador decide para onde a função é compilada; a política decide onde ela roda.**

```cpp
__host__ __device__ float para_celsius(float bruto, float ganho, float offset) {
    return bruto * ganho + offset;
}
```

Com `__host__ __device__`, o `nvcc` compila a função duas vezes: uma para a CPU e outra para a GPU. O programa aplica o mesmo `thrust::transform` ao mesmo frame térmico sintético de 640×512 (327.680 pixels, ~1,3 MB em `float`) duas vezes. A única diferença é a política: `thrust::host` roda na CPU e `thrust::device` roda na GPU. Depois compara as duas saídas bit a bit e com uma referência em `double`.

O ganho (0,04 K por contagem) e o modelo linear são didáticos. O frame é sintético: fundo de ~20 °C e um ponto quente de 40×40 pixels em ~70 °C.

## Como rodar

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH   # veja ../REQUISITOS.md
cmake -S . -B build
cmake --build build
ctest --test-dir build -V -R c02
cmake --build build --target c02_profile    # Nsight Systems
```

| Teste | O que confere |
|---|---|
| `c02_resultado` | CPU e GPU dentro de 1e-3 °C da referência em `double` |
| `c02_cpu_instrucao` | versão de CPU de `para_celsius`: `mulss` + `addss` (objdump) |
| `c02_ptx` | versão de GPU no PTX: `fma.rn.f32` |
| `c02_sass` | versão de GPU no código de máquina `sm_86`: `FFMA` (cuobjdump) |
| `c02_sem_magica` | função `__device__` chamando função de host: o `nvcc` **recusa** |
| `c02_so_aviso` | a mesma chamada dentro de `__host__ __device__`: o `nvcc` só **avisa** |
| `c02_so_aviso_resultado` | esse programa compila e roda sem erro de CUDA, mas a GPU devolve o resultado errado |
| `c02_so_aviso_werror` | com `-Werror all-warnings`, o aviso vira erro e o programa não compila |

## Registro de execução

**2026-12-10**, RTX 3050 6GB Laptop (`sm_86`), driver 595.112.07, CUDA 13.5.1 (nvcc V13.5.79, CCCL 3.5.0), g++ 15.2.0, Ubuntu 26.04.1. Os 13 testes do repositório passaram (5 do cap. 01 e 8 deste).

### A mesma linha, dois conjuntos de instruções

| Lado | Ferramenta | Instrução de `bruto * ganho + offset` |
|---|---|---|
| CPU (o `nvcc` entrega ao g++ com as opções padrão) | `objdump -d` | `mulss %xmm1,%xmm0` · `addss %xmm2,%xmm0` |
| GPU, PTX | `nvcc -ptx` | `fma.rn.f32 %f4, %f1, %f2, %f3;` |
| GPU, SASS `sm_86` | `cuobjdump -sass` | `FFMA R9, R13, UR6, R0 ;` (sub-rotina chamada 10 vezes no kernel de transformação) |

Na CPU **não** sai `vfmadd132ss`. O `nvcc` passa a parte de host ao g++ sem `-mfma`, e o g++ mira um x86-64 genérico (veja o cap. 01).

### CPU e GPU não dão o mesmo número

| Medida | Valor |
|---|---|
| Pixels com bits diferentes entre CPU e GPU | **301.231 de 327.680 (91,9 %)** |
| Maior diferença CPU × GPU | 1,526e-05 °C |
| Maior erro da CPU contra `double` | 1,526e-05 °C |
| Maior erro da GPU contra `double` | 3,714e-06 °C |
| Média do frame / máxima | 26,1203 °C / 70,8300 °C |

A GPU usa FMA (um arredondamento) e a CPU multiplica e depois soma (dois arredondamentos). Por isso a GPU ficou cerca de 4 vezes mais perto da referência, e 9 em cada 10 pixels diferem no último bit. Comparar CPU e GPU exige tolerância, nunca igualdade.

### Sem troca mágica, e um caso silencioso

- **Função `__device__` chamando função de host:** o `nvcc` recusa.
  `error: calling a __host__ function("registra_no_log(float)") from a __device__ function("para_celsius_com_log") is not allowed`
- **A mesma chamada dentro de `__host__ __device__`:** o `nvcc` 13.5.79 só avisa.
  `warning #20011-D: calling a __host__ function("registra_no_log(float)") from a __host__ __device__ function("ParaCelsiusComLog::operator () const") is not allowed`
  O programa compila e roda. `cudaDeviceSynchronize` devolve `no error` e o `compute-sanitizer` relata `ERROR SUMMARY: 0 errors`. Mesmo assim, **a GPU não escreve a saída**: os 16 pixels continuam com o valor inicial (-1,0000) em vez de 18,8500 °C.
- **A defesa:** `-Werror all-warnings` transforma o aviso em `error #20011-D`, e o programa não compila.

### Profiling (Nsight Systems 2026.5.2, `--trace=cuda`)

- A primeira chamada de CUDA (`cudaMallocManaged`) levou 136,8 ms: é a inicialização do contexto, não o cálculo.
- O kernel de transformação levou 1,05 ms no frame.
- Houve 2,1 MB de migração de memória unificada do host para o device e 8,4 MB no sentido contrário.

Com um frame só, isso não serve para dizer que a GPU foi mais rápida que a CPU. Medir velocidade é assunto de capítulo próprio.
