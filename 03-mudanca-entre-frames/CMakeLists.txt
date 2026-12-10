# Capítulo 03: a maior mudança entre dois frames, sem vetor no meio (fusão).

include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 03 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c03_mudanca src/main.cu)
target_compile_features(c03_mudanca PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c03_mudanca PRIVATE -O2)

# As três versões dão o mesmo máximo (12,75 °C: salto de 12,5 + 0,25 do fundo) e o "OK".
add_test(NAME c03_resultado COMMAND c03_mudanca)
set_tests_properties(c03_resultado PROPERTIES
    PASS_REGULAR_EXPRESSION "fundida +12\\.7500.*versoes_iguais sim\nOK")

get_filename_component(C03_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C03_NSYS NAMES nsys HINTS ${C03_CUDA_BIN})
if(C03_NSYS)
    add_custom_target(c03_profile
        COMMAND ${C03_NSYS} profile --force-overwrite=true --trace=cuda
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c03_mudanca $<TARGET_FILE:c03_mudanca>
        DEPENDS c03_mudanca
        COMMENT "c03_profile: nsys nas três versões"
        VERBATIM)
endif()
