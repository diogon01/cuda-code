# Requisitos

O que a máquina precisa para compilar, testar e medir os exemplos. Confira tudo de uma vez com:

```bash
tools/verifica-ambiente.sh
```

## Hardware

| Item | Mínimo | Máquina de referência |
|---|---|---|
| GPU NVIDIA | arquitetura que o CUDA 13 aceite (`compute_75` ou mais nova) | GeForce RTX 3050 6GB Laptop, Ampere, capacidade 8.6 (`sm_86`) |
| Memória de GPU | 6 GB: todo exemplo cabe nisso | 6 GB |
| CPU | x86-64 | Intel Core i5-13420H (com FMA) |
| Disco | ~4 GB para o toolkit | — |

## Sistema e driver

| Item | Exigência | Testado |
|---|---|---|
| Sistema | Linux suportado pelo CUDA 13.5 | Ubuntu 26.04.1 LTS, kernel 7.0.0-48 |
| Driver NVIDIA | **>= 580** (compatibilidade de versão menor do CUDA 13.x) | 595.112.07 (o `nvidia-smi` mostra "CUDA Version: 13.2") |

O driver **não** precisa ser o 620 que acompanha o CUDA 13.5. Com o 595, um programa compilado com a 13.5 roda (runtime 13050, driver 13020), mas os recursos novos da 13.5 que exigem o ramo R620 ficam indisponíveis. Os exemplos compilam direto para a arquitetura da placa (`sm_86`), sem depender de JIT de PTX.

## CUDA Toolkit 13.5 (sem trocar o driver)

```bash
wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2604/x86_64/cuda-keyring_1.1-1_all.deb
sudo dpkg -i cuda-keyring_1.1-1_all.deb
sudo apt update
apt-get -s install cuda-toolkit-13-5          # simulação: confira que nenhum pacote do driver muda
sudo apt-mark hold nvidia-settings            # o pin do repositório da NVIDIA tentaria levá-lo ao 620
sudo apt install cuda-toolkit-13-5
```

- Instale **só** `cuda-toolkit-13-5`. Os metapacotes `cuda` e `cuda-drivers` trocam o driver.
- O toolkit fica em `/usr/local/cuda-13.5` e não entra no `PATH` sozinho:

```bash
export PATH=/usr/local/cuda-13.5/bin:$PATH
```

O pacote traz o que o livro usa: `nvcc`, CCCL (Thrust, CUB e libcu++; no CUDA 13 os cabeçalhos ficam em `include/cccl/`, e o `nvcc` acrescenta esse caminho sozinho), `cuobjdump` e `nvdisasm`, `compute-sanitizer`, `cuda-gdb`, NVTX, Nsight Systems (`nsys`) e Nsight Compute (`ncu`).

## Ferramentas de build e medição

| Ferramenta | Para quê | Pacote no Ubuntu | Testado |
|---|---|---|---|
| CMake >= 3.24 | build de todos os capítulos | `cmake` | 4.2.3 |
| g++ (host compiler do `nvcc`) | parte de CPU | `build-essential` | 15.2.0 |
| objdump | desassemblar binários x86 | `binutils` | 2.46 |
| clang++ | variante Jetson (AArch64) do cap. 01, compilação cruzada | `clang-21` | 21.1.8 |
| llvm-objdump | desassemblar AArch64 (o objdump do GNU daqui não lê) | `llvm-21` | 21 |
| perf (opcional) | instruções e ciclos no alvo de profiling de CPU | `linux-tools-common` + `linux-tools-$(uname -r)` | 7.0.14, bloqueado por `kernel.perf_event_paranoid = 4` |

```bash
sudo apt install build-essential cmake binutils clang-21 llvm-21
```

O `perf` é opcional. Sem permissão, o alvo de profiling cai para tempo de parede. Liberar o `perf` exige mudar `kernel.perf_event_paranoid`, que é configuração de segurança do sistema: decisão sua, não do livro.

## Registro

| Data | Toolkit | nvcc | CCCL | Nsight Systems | Nsight Compute | Driver | Teste mínimo |
|---|---|---|---|---|---|---|---|
| 2026-12-10 | 13.5.1 (`cuda-toolkit-13-5` 13.5.1-1) | V13.5.79 | 3.5.0 | 2026.5.2.448 | 2026.4.1.0 | 595.112.07 | `tools/verifica-ambiente.sh`: tudo ok; kernel de 1 thread gravou 42, runtime 13050 sobre driver 13020 |
