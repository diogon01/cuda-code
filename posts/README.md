# Série de posts: estudando CUDA C++ moderno com exemplos de robótica

Um post no LinkedIn por etapa do estudo. Cada post traz **um** fato medido na minha máquina e aponta para a pasta do exemplo neste repositório.

## Regras da série

- O exemplo e o texto são meus. Nada de código, exercício, solução, figura ou texto do curso.
- Posso dizer que estou fazendo o curso; não posso sugerir afiliação, parceria ou endosso da NVIDIA.
- Só publico número ou saída que rodou, com a versão do toolkit e do driver.
- A avaliação final do curso não vira post antes de eu resolver e nem depois: a solução é minha e não é publicada.

## Sequência

| # | Etapa do estudo | Ideia do post | Pasta | Status |
|---|---|---|---|---|
| 01 | Onde o código roda | A mesma linha de C++ vira instruções diferentes no notebook, na Jetson e na GPU (o `g++` comum nem gera FMA) | `01-onde-o-codigo-roda/` | código pronto (parte CPU); falta GPU e texto |
| 02 | Algoritmos prontos | Mapa térmico: o mesmo cálculo na CPU e na GPU, trocando só a política de execução | a criar | ideia |
| 03 | Iteradores e fusão | Estatísticas do frame da câmera sem cópia extra | a criar | ideia |
| 04 | Dados 2D | A imagem térmica como grade 2D com `mdspan` | a criar | ideia |
| 05 | Pensar em paralelo | Temperatura média por componente inspecionado | a criar | ideia |
| 06 | Onde os dados moram | Frames que ficam na GPU do começo ao fim | a criar | ideia |
| 07 | Assincronia | Câmera → GPU → disco sem travar o UAV, visto no Nsight Systems | a criar | ideia |
| 08 | Streams e memória *pinned* | Uma fila por câmera | a criar | ideia |
| 09 | Primeiro kernel | Limiar de ponto quente na imagem térmica | a criar | ideia |
| 10 | Atomics e memória compartilhada | Histograma de temperaturas de um painel | a criar | ideia |
| 11 | Certificado | O que aprendi, com o certificado quando sair | — | depois do curso |
