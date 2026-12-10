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
| 01 | Onde o código roda | A mesma linha de C++ vira instruções diferentes no notebook, na Jetson e na GPU (o `g++` comum nem gera FMA) | `01-onde-o-codigo-roda/` | código pronto; a medição da GPU está no 02 |
| 02 | Espaços de execução | O especificador decide para onde a função é compilada; a política decide onde ela roda. CPU e GPU discordam no último bit em 91,9 % dos pixels, e uma chamada de host dentro de `__host__ __device__` passa só com aviso, e a GPU não escreve a saída, sem erro nenhum | `02-especificador-e-politica/` | código pronto; falta texto |
| 03 | Iteradores e fusão | Maior mudança de temperatura entre duas passadas: sem o vetor do meio, o mesmo cálculo cai exatamente pela metade do tempo (2,00×), porque a GPU estava esperando a memória | `03-mudanca-entre-frames/` | código pronto; falta texto |
| 04 | Dados em grade | `mdspan` no lote de frames térmicos (3D): com dimensões fixas custa zero (888 contra 880 instruções, mesmo tempo); com dimensões em tempo de execução gera 2,2× mais instruções e mesmo assim não fica mais lento | `04-grade-termica-mdspan/` | código pronto; falta texto |
| 05 | Pensar em paralelo | Média de cada frame num lote de 64: o laço serial escondido dentro do algoritmo da GPU usa 3,6 % da banda; a CUB chega a 96 % e ainda erra 160× menos | `05-media-por-frame/` | código pronto; falta texto |
| 06 | Onde os dados moram | A CPU só leu o frame, e a memória unificada levou tudo de volta para a GPU página por página: o passo seguinte ficou 12× mais lento. Com memória explícita, copia-se num sentido só | `06-onde-os-dados-moram/` | código pronto; falta texto |
| R1 | Recapitulando a parte 1 | A parte 1 em 6 números medidos e uma regra para cada um (tabela "Parte 1 em 6 números" no README da raiz). Fecha a fase das bibliotecas e prepara a próxima: a cópia CPU↔GPU custa ~6 GB/s e trava o programa; a parte 2 é como esconder esse custo | raiz do repositório | texto a partir dos posts 01–06 |
| 07 | Assincronia | Gravar o registro da missão enquanto a GPU filtra o próximo frame: 1,5× mais rápido, no teto previsto. E o cronômetro que mente: a chamada assíncrona "leva" 0,003 ms porque só enfileira o trabalho | `07-gravar-enquanto-calcula/` | código pronto; falta texto |
| 08 | Streams e memória fixada | Duas filas na GPU e a cópia "assíncrona" ainda segurou a CPU por 10 ms, com 0 % de sobreposição. Trocando só o tipo de memória da CPU para fixada: a chamada volta em 5 µs e 100 % da cópia anda junto com o cálculo (1,2× no total). E a cópia não ficou mais rápida: o limite é o PCIe ×4 | `08-copiar-sem-parar/` | código pronto; falta texto |
| 09 | Primeiro kernel | O mesmo kernel de ponto quente: 1,2 s com 1 thread, 25,6 ms com um bloco, 0,68 ms com uma thread por pixel (até 1.949×). E à mão ele só empata com a biblioteca (0,677 × 0,680 ms) | `09-primeiro-kernel/` | código pronto; falta texto |
| 10 | Atomics e memória compartilhada | Histograma de temperaturas de um painel | a criar | ideia |
| 11 | Certificado | O que aprendi, com o certificado quando sair | — | depois do curso |
