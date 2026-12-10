# Capítulo 06: onde os dados moram (universal_vector x host/device explícitos).
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 06 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c06_memoria src/main.cu)
target_compile_features(c06_memoria PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c06_memoria PRIVATE -O2)

add_test(NAME c06_resultado COMMAND c06_memoria)
set_tests_properties(c06_resultado PROPERTIES PASS_REGULAR_EXPRESSION "erro_cuda no error\nOK")

# Linha do tempo com a migração de memória unificada (cuda-um-*).
get_filename_component(C06_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C06_NSYS NAMES nsys HINTS ${C06_CUDA_BIN})
if(C06_NSYS)
    add_custom_target(c06_profile
        COMMAND ${C06_NSYS} profile --force-overwrite=true --trace=cuda
                --sample=none --cpuctxsw=none --stats=true
                --cuda-um-cpu-page-faults=true --cuda-um-gpu-page-faults=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c06_memoria $<TARGET_FILE:c06_memoria>
        DEPENDS c06_memoria
        COMMENT "c06_profile: nsys com as faltas de página da memória unificada"
        VERBATIM)
endif()
