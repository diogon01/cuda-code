# cuda-code

Código companheiro do livro de **CUDA C++ para robótica** da 42 Robotics (título em definição) e da série de posts em que eu conto o meu estudo de CUDA C++ moderno.

Todos os exemplos são **próprios** e vêm da robótica: imagem térmica de inspeção, câmera em UAV, nuvem de pontos, Jetson e ROS 2.

## Parte 1 em 6 números

Tudo medido numa RTX 3050 6GB Laptop com CUDA 13.5.1 (registros completos no README de cada pasta).

| # | Regra | O número que a sustenta | Pasta |
|---|---|---|---|
| 01 | A mesma linha de C++ vira instruções diferentes em cada processador | sem `-mfma`, o `g++` gera multiplicação e soma separadas; com FMA o erro cai de 1,3e-05 para 1,4e-06 | `01-onde-o-codigo-roda/` |
| 02 | O especificador diz onde a função **pode** rodar; a política diz onde o algoritmo **roda** | CPU e GPU discordam no último bit em 91,9 % dos pixels; chamar host dentro de `__host__ __device__` dá só aviso e a GPU não escreve nada | `02-especificador-e-politica/` |
| 03 | Na GPU, o gargalo costuma ser a memória: funda as operações | sem o vetor intermediário, o mesmo cálculo levou metade do tempo (2,00×) | `03-mudanca-entre-frames/` |
| 04 | Abstração legível pode custar zero | `mdspan` com dimensões fixas: 888 contra 880 instruções, mesmo tempo | `04-grade-termica-mdspan/` |
| 05 | Código na GPU não é código paralelo; prefira a biblioteca pronta | laço serial dentro do algoritmo: 3,6 % da banda; redução segmentada da CUB: 96 % | `05-media-por-frame/` |
| 06 | Diga ao programa onde os dados moram | memória unificada: o passo depois de a CPU ler ficou 12× mais lento; memória explícita: 1,1× | `06-onde-os-dados-moram/` |

O que fica para a parte 2: a cópia GPU → CPU do capítulo 06 levou ~11 ms para 64 MiB (~6 GB/s) com o programa parado esperando. A próxima etapa é fazer essa cópia acontecer enquanto a GPU trabalha.

## Como está organizado

| Pasta | O que tem |
|---|---|
| `NN-slug/` | Um exemplo por capítulo: CMake, README, teste (GPU comparada a uma referência na CPU) e um alvo de *profiling* |
| `posts/` | Roteiro da série de posts; cada post aponta para a pasta do exemplo que ele mostra |

Os capítulos entram aos poucos, conforme rodam.

## Requisitos

Veja [`REQUISITOS.md`](REQUISITOS.md) e confira a sua máquina com `tools/verifica-ambiente.sh`.

## Máquina de referência

Os exemplos precisam caber em **6 GB de memória de GPU** e são executados numa RTX 3050 Laptop (arquitetura Ampere, `sm_86`) com Ubuntu 26.04. A versão do CUDA Toolkit e do driver em que cada exemplo rodou fica registrada no README da pasta.

## Aviso

Projeto independente, sem afiliação com a NVIDIA nem endosso dela. CUDA, Jetson e Nsight são marcas da NVIDIA Corporation. Nenhum código, exercício ou solução de curso de terceiros está neste repositório.

## Licença

MIT. Veja `LICENSE`.
