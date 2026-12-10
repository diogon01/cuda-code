# cuda-code: um exemplo por capítulo.
cmake_minimum_required(VERSION 3.24)
project(cuda_code LANGUAGES CXX)

enable_testing()

add_subdirectory(01-onde-o-codigo-roda)
add_subdirectory(02-especificador-e-politica)
add_subdirectory(03-mudanca-entre-frames)
add_subdirectory(04-grade-termica-mdspan)
add_subdirectory(05-media-por-frame)
add_subdirectory(06-onde-os-dados-moram)
add_subdirectory(07-gravar-enquanto-calcula)
add_subdirectory(08-copiar-sem-parar)
add_subdirectory(09-primeiro-kernel)
