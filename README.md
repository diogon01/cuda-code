# cuda-code

Código companheiro do livro de **CUDA C++ para robótica** da 42 Robotics (título em definição) e da série de posts em que eu conto o meu estudo de CUDA C++ moderno.

Todos os exemplos são **próprios** e vêm da robótica: imagem térmica de inspeção, câmera em UAV, nuvem de pontos, Jetson e ROS 2.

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
