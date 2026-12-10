# Capítulo 02: o especificador e a política.
#
#   c02_politica   para_celsius __host__ __device__, chamada com thrust::host
#                  e com thrust::device sobre o mesmo frame 640x512
#
# Testes:
#   c02_resultado     roda e confere a saída contra double (e o "OK")
#   c02_cpu_instrucao objdump da versão de CPU de para_celsius
#   c02_ptx           a linha vira fma.rn.f32 no PTX
#   c02_sass          a linha vira FFMA no código de máquina sm_86
#   c02_sem_magica    o nvcc recusa função __device__ que chama função de host
#   c02_so_aviso*     a mesma chamada em __host__ __device__: só aviso, e a GPU
#                     devolve o resultado errado sem erro de CUDA

include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 02 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)  # RTX 3050; 87 na Jetson Orin
endif()
enable_language(CUDA)

set(C02_SRC ${CMAKE_CURRENT_SOURCE_DIR}/src)

add_executable(c02_politica ${C02_SRC}/main.cu)
target_compile_features(c02_politica PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c02_politica PRIVATE -O2)

# ---- Resultado -----------------------------------------------------------
add_test(NAME c02_resultado COMMAND c02_politica)
set_tests_properties(c02_resultado PROPERTIES
    PASS_REGULAR_EXPRESSION "pixels 327680.*\nOK")

# ---- Instrução na CPU ----------------------------------------------------
find_program(C02_OBJDUMP NAMES objdump REQUIRED)
add_test(NAME c02_cpu_instrucao COMMAND ${CMAKE_COMMAND}
    -DOBJDUMP=${C02_OBJDUMP} -DARQUIVO=$<TARGET_FILE:c02_politica>
    -DESPERADO=mulss,addss -DPROIBIDO=vfmadd132ss
    -P ${CMAKE_CURRENT_SOURCE_DIR}/../01-onde-o-codigo-roda/cmake/confere_instrucao.cmake)

# ---- Instrução na GPU: PTX e SASS ----------------------------------------
get_filename_component(C02_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C02_CUOBJDUMP NAMES cuobjdump HINTS ${C02_CUDA_BIN} REQUIRED)
set(C02_CONFERE_GPU ${CMAKE_CURRENT_SOURCE_DIR}/cmake/confere_gpu.cmake)
add_test(NAME c02_ptx COMMAND ${CMAKE_COMMAND}
    -DNVCC=${CMAKE_CUDA_COMPILER} -DFONTE=${C02_SRC}/main.cu
    -DARCH=${CMAKE_CUDA_ARCHITECTURES} -DMODO=ptx -P ${C02_CONFERE_GPU})
add_test(NAME c02_sass COMMAND ${CMAKE_COMMAND}
    -DCUOBJDUMP=${C02_CUOBJDUMP} -DARQUIVO=$<TARGET_FILE:c02_politica>
    -DMODO=sass -P ${C02_CONFERE_GPU})

# ---- Sem troca mágica ----------------------------------------------------
# 1. Função __device__ chamando função de host: o nvcc recusa (erro).
set(C02_NVCC_ARGS -arch=sm_${CMAKE_CUDA_ARCHITECTURES} -std=c++20)
add_test(NAME c02_sem_magica COMMAND ${CMAKE_CUDA_COMPILER} ${C02_NVCC_ARGS}
    -c ${C02_SRC}/sem_magica.cu -o ${CMAKE_CURRENT_BINARY_DIR}/sem_magica.o)
set_tests_properties(c02_sem_magica PROPERTIES
    PASS_REGULAR_EXPRESSION "error: calling a __host__ function.*registra_no_log.*from a __device__ function.*is not allowed")

# 2. A mesma chamada dentro de __host__ __device__: só aviso (#20011-D).
add_test(NAME c02_so_aviso COMMAND ${CMAKE_CUDA_COMPILER} ${C02_NVCC_ARGS}
    -c ${C02_SRC}/so_aviso.cu -o ${CMAKE_CURRENT_BINARY_DIR}/so_aviso_teste.o)
set_tests_properties(c02_so_aviso PROPERTIES
    PASS_REGULAR_EXPRESSION "warning #20011-D: calling a __host__ function.*registra_no_log.*from a __host__ __device__ function")

# 3. O programa compila e roda, mas a GPU devolve o resultado errado.
#    O teste registra o comportamento medido no nvcc 13.5.79: se uma versão
#    futura do nvcc mudar isso, ele falha e o livro precisa ser revisto.
add_executable(c02_so_aviso ${C02_SRC}/so_aviso.cu)
target_compile_features(c02_so_aviso PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c02_so_aviso PRIVATE -diag-suppress=20011)  # o aviso é o assunto; já testado acima
add_test(NAME c02_so_aviso_resultado COMMAND c02_so_aviso)
set_tests_properties(c02_so_aviso_resultado PROPERTIES
    PASS_REGULAR_EXPRESSION "erro_cuda no error.*RESULTADO ERRADO")

# 4. A defesa: com -Werror all-warnings o aviso vira erro e nada compila.
add_test(NAME c02_so_aviso_werror COMMAND ${CMAKE_CUDA_COMPILER} ${C02_NVCC_ARGS}
    -Werror all-warnings -c ${C02_SRC}/so_aviso.cu -o ${CMAKE_CURRENT_BINARY_DIR}/so_aviso_werror.o)
set_tests_properties(c02_so_aviso_werror PROPERTIES WILL_FAIL TRUE)

# ---- Profiling -----------------------------------------------------------
# Linha do tempo do Nsight Systems: só a API CUDA e os kernels (sem amostrar a
# CPU, que o perf_event_paranoid desta máquina bloquearia).
find_program(C02_NSYS NAMES nsys HINTS ${C02_CUDA_BIN})
if(C02_NSYS)
    add_custom_target(c02_profile
        COMMAND ${C02_NSYS} profile --force-overwrite=true --trace=cuda
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c02_politica $<TARGET_FILE:c02_politica>
        DEPENDS c02_politica
        COMMENT "c02_profile: nsys na versão host + device"
        VERBATIM)
endif()
