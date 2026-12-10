# Capítulo 08: copiar sem parar a GPU (streams e memória fixada).
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 08 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c08_copiar src/main.cu)
target_compile_features(c08_copiar PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c08_copiar PRIVATE -O2)

add_test(NAME c08_resultado COMMAND c08_copiar ${CMAKE_CURRENT_BINARY_DIR})
set_tests_properties(c08_resultado PROPERTIES PASS_REGULAR_EXPRESSION "mesmo_resultado sim.*erro_cuda no error\nOK")

get_filename_component(C08_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C08_NSYS NAMES nsys HINTS ${C08_CUDA_BIN})
if(C08_NSYS)
    add_custom_target(c08_profile
        COMMAND ${C08_NSYS} profile --force-overwrite=true --trace=cuda,nvtx
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c08_copiar $<TARGET_FILE:c08_copiar> ${CMAKE_CURRENT_BINARY_DIR}
        DEPENDS c08_copiar
        COMMENT "c08_profile: nsys com streams, cópias e faixas NVTX"
        VERBATIM)
endif()
