# Versão GPU (ainda não existe)

Esta pasta recebe a versão CUDA do capítulo depois que o CUDA Toolkit estiver
instalado e o código tiver rodado na RTX 3050.

O plano:

- `para_celsius` marcada para rodar também no device;
- um `CMakeLists.txt` aqui dentro, que o `CMakeLists.txt` do capítulo inclui
  sozinho quando o arquivo existir e o CUDA for encontrado;
- a mesma verificação das variantes de CPU: o PTX (`nvcc -ptx`) e o SASS
  `sm_86` (`cuobjdump -sass`) da linha `bruto * ganho + offset`.

Nada de código GPU aqui antes de ele rodar.
