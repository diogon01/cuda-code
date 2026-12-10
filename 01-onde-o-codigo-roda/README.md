# 01 · Onde o código roda

Uma linha de C++, a conversão radiométrica da câmera térmica, compilada para três alvos de CPU. O desassemblado mostra que **cada processador recebe instruções diferentes**:

```cpp
float para_celsius(float bruto, float ganho, float offset) {
    return bruto * ganho + offset;
}
```

O programa converte um "frame" sintético de 16 pixels de contagens brutas para °C, imprime cada pixel e a média, e compara com uma referência em `double`. O ganho (0,04 K por contagem) e o modelo linear são didáticos: a curva de uma câmera real não é necessariamente linear.

## Variantes

| Alvo CMake | Compilação | Instrução esperada em `para_celsius` |
|---|---|---|
| `c01_comum` | `g++ -O2` (x86-64 genérico) | `mulss` + `addss` (sem FMA) |
| `c01_fma` | `g++ -O2 -mfma` | `vfmadd132ss` |
| `c01_jetson` | `clang++ -O2 --target=aarch64-linux-gnu -c` | `fmadd` |

A variante Jetson gera **só o objeto** de `para_celsius`: esta máquina não tem sysroot ARM para ligar um executável, e o arquivo da função não usa nenhum cabeçalho de propósito.

## Como rodar

```bash
cmake -S . -B build
cmake --build build
ctest --test-dir build -V -R c01           # resultado + instrução de cada variante
cmake --build build --target c01_profile   # perf stat, ou tempo de parede sem permissão
```

Os testes:

- `c01_comum_resultado` e `c01_fma_resultado`: média de 31,7500 °C (conta feita à mão no `CMakeLists.txt`) e erro máximo contra `double` abaixo de 1e-3 °C;
- `c01_*_instrucao`: desassembla (`objdump`, ou `llvm-objdump` para AArch64) e confere a instrução esperada e a ausência da outra.

## Registro de execução

**2026-12-10**, Intel Core i5-13420H, Ubuntu 26.04.1, CMake 4.2.3, g++ 15.2.0, clang 21.1.8, GNU objdump 2.46 e llvm-objdump 21. Os 5 testes passaram.

| Variante | Desassemblado de `para_celsius` | Média | Erro máx. vs `double` |
|---|---|---|---|
| `c01_comum` | `mulss %xmm1,%xmm0` · `addss %xmm2,%xmm0` | 31,7500 °C | 1,284e-05 °C |
| `c01_fma` | `vfmadd132ss %xmm1,%xmm2,%xmm0` | 31,7500 °C | 1,401e-06 °C |
| `c01_jetson` | `fmadd s0, s0, s1, s2` | não executado | não executado |

- A FMA arredonda uma vez, e multiplicar-depois-somar arredonda duas. Neste frame, a variante com FMA ficou cerca de 9 vezes mais perto da referência em `double`. A média impressa é a mesma nas duas (`0x41fe0000`).
- A variante Jetson foi **só compilada e desassemblada** nesta máquina x86. Não rodou numa Jetson.
- `perf stat` não rodou: o kernel daqui está com `kernel.perf_event_paranoid = 4`. O alvo `c01_profile` caiu para o tempo de parede, que fica em milissegundos e não serve de comparação.

## GPU

A versão CUDA entra em `gpu/` depois que o CUDA Toolkit estiver instalado e o código tiver rodado. Veja `gpu/README.md`.
