# Capítulo 04: a grade térmica com mdspan.
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 04 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c04_mdspan src/main.cu)
target_compile_features(c04_mdspan PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c04_mdspan PRIVATE -O2)

add_test(NAME c04_resultado COMMAND c04_mdspan)
set_tests_properties(c04_resultado PROPERTIES
    PASS_REGULAR_EXPRESSION "pixels_manual_vs_mdspan_diferentes 0.*\nOK")

# Código de máquina dos três kernels.
get_filename_component(C04_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C04_CUOBJDUMP NAMES cuobjdump HINTS ${C04_CUDA_BIN} REQUIRED)
add_test(NAME c04_sass COMMAND ${CMAKE_COMMAND}
    -DCUOBJDUMP=${C04_CUOBJDUMP} -DARQUIVO=$<TARGET_FILE:c04_mdspan>
    -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/conta_instrucoes.cmake)
set_tests_properties(c04_sass PROPERTIES PASS_REGULAR_EXPRESSION "\nOK")

find_program(C04_NSYS NAMES nsys HINTS ${C04_CUDA_BIN})
if(C04_NSYS)
    add_custom_target(c04_profile
        COMMAND ${C04_NSYS} profile --force-overwrite=true --trace=cuda
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c04_mdspan $<TARGET_FILE:c04_mdspan>
        DEPENDS c04_mdspan
        COMMENT "c04_profile: nsys nas três versões"
        VERBATIM)
endif()
