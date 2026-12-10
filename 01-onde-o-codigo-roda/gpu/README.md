# Versão GPU

A medição da GPU para a mesma linha (`bruto * ganho + offset`) está no capítulo 02, em `../../02-especificador-e-politica/`, porque é lá que entram `__host__ __device__` e a política de execução:

- PTX: `fma.rn.f32`
- SASS `sm_86` (RTX 3050): `FFMA`

Esta pasta fica reservada para uma versão GPU própria do capítulo 01, se o livro precisar.
