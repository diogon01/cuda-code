# Capítulo 07: gravar enquanto a GPU calcula (síncrono x sobreposto).
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 07 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c07_gravar src/main.cu)
target_compile_features(c07_gravar PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c07_gravar PRIVATE -O2)

add_test(NAME c07_resultado COMMAND c07_gravar ${CMAKE_CURRENT_BINARY_DIR})
set_tests_properties(c07_resultado PROPERTIES PASS_REGULAR_EXPRESSION "mesmo_resultado sim.*erro_cuda no error\nOK")

# Linha do tempo com as faixas NVTX (CPU grava / GPU calcula).
get_filename_component(C07_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C07_NSYS NAMES nsys HINTS ${C07_CUDA_BIN})
if(C07_NSYS)
    add_custom_target(c07_profile
        COMMAND ${C07_NSYS} profile --force-overwrite=true --trace=cuda,nvtx
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c07_gravar $<TARGET_FILE:c07_gravar> ${CMAKE_CURRENT_BINARY_DIR}
        DEPENDS c07_gravar
        COMMENT "c07_profile: nsys com faixas NVTX"
        VERBATIM)
endif()
