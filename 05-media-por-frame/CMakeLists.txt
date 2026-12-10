# Capítulo 05: média por frame e o laço serial escondido no algoritmo paralelo.
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 05 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c05_media_por_frame src/main.cu)
target_compile_features(c05_media_por_frame PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c05_media_por_frame PRIVATE -O2 $<$<COMPILE_LANGUAGE:CUDA>:--extended-lambda>)

add_test(NAME c05_resultado COMMAND c05_media_por_frame)
set_tests_properties(c05_resultado PROPERTIES PASS_REGULAR_EXPRESSION "erro_cuda no error\nOK")

get_filename_component(C05_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C05_NSYS NAMES nsys HINTS ${C05_CUDA_BIN})
if(C05_NSYS)
    add_custom_target(c05_profile
        COMMAND ${C05_NSYS} profile --force-overwrite=true --trace=cuda
                --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c05_media_por_frame $<TARGET_FILE:c05_media_por_frame>
        DEPENDS c05_media_por_frame
        COMMENT "c05_profile: nsys nas três versões"
        VERBATIM)
endif()
