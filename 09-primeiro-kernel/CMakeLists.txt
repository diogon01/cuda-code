# Capítulo 09: o primeiro kernel (threads, blocos e laço com passo da grade).
include(CheckLanguage)
check_language(CUDA)
if(NOT CMAKE_CUDA_COMPILER)
    message(WARNING "nvcc não encontrado: capítulo 09 desligado (veja REQUISITOS.md)")
    return()
endif()
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
    set(CMAKE_CUDA_ARCHITECTURES 86)
endif()
enable_language(CUDA)

add_executable(c09_kernel src/main.cu)
target_compile_features(c09_kernel PRIVATE cxx_std_20 cuda_std_20)
target_compile_options(c09_kernel PRIVATE -O2 $<$<COMPILE_LANGUAGE:CUDA>:--extended-lambda>)

add_test(NAME c09_resultado COMMAND c09_kernel)
set_tests_properties(c09_resultado PROPERTIES PASS_REGULAR_EXPRESSION "erro_cuda no error\nOK")

get_filename_component(C09_CUDA_BIN ${CMAKE_CUDA_COMPILER} DIRECTORY)
find_program(C09_NSYS NAMES nsys HINTS ${C09_CUDA_BIN})
if(C09_NSYS)
    add_custom_target(c09_profile
        COMMAND ${C09_NSYS} profile --force-overwrite=true --trace=cuda --sample=none --cpuctxsw=none --stats=true
                -o ${CMAKE_CURRENT_BINARY_DIR}/c09_kernel $<TARGET_FILE:c09_kernel>
        DEPENDS c09_kernel
        COMMENT "c09_profile: nsys com as quatro configurações"
        VERBATIM)
endif()
