# Capítulo 01: onde o código roda.
#
# A mesma fonte em três variantes de CPU:
#   c01_comum   g++ -O2           -> mulss + addss (x86-64 genérico, sem FMA)
#   c01_fma     g++ -O2 -mfma     -> vfmadd132ss
#   c01_jetson  clang++ -O2 --target=aarch64-linux-gnu -> fmadd
#               (só o objeto de para_celsius: não há sysroot ARM nesta
#                máquina para ligar um executável; roda-se na Jetson)
#
# Sem CMAKE_BUILD_TYPE de propósito: o -O2 é explícito em cada variante,
# para a medição não depender do -O3 do modo Release.

set(C01_SRC ${CMAKE_CURRENT_SOURCE_DIR}/src)

# ---- 1. g++ comum --------------------------------------------------------
add_executable(c01_comum ${C01_SRC}/main.cpp ${C01_SRC}/radiometria.cpp)
target_compile_options(c01_comum PRIVATE -O2)

# ---- 2. g++ com FMA ------------------------------------------------------
add_executable(c01_fma ${C01_SRC}/main.cpp ${C01_SRC}/radiometria.cpp)
target_compile_options(c01_fma PRIVATE -O2 -mfma)

foreach(alvo c01_comum c01_fma)
    target_compile_features(${alvo} PRIVATE cxx_std_20)
    target_compile_options(${alvo} PRIVATE -Wall -Wextra)
endforeach()

# ---- 3. Jetson (AArch64), compilação cruzada com clang -------------------
find_program(C01_CLANGXX NAMES clang++ clang++-21)
find_program(C01_LLVM_OBJDUMP NAMES llvm-objdump llvm-objdump-21)
set(C01_JETSON_OBJ ${CMAKE_CURRENT_BINARY_DIR}/radiometria-aarch64.o)
if(C01_CLANGXX)
    add_custom_command(
        OUTPUT ${C01_JETSON_OBJ}
        COMMAND ${C01_CLANGXX} -O2 --target=aarch64-linux-gnu
                -c ${C01_SRC}/radiometria.cpp -o ${C01_JETSON_OBJ}
        DEPENDS ${C01_SRC}/radiometria.cpp
        COMMENT "c01_jetson: para_celsius para AArch64 (clang --target)")
    add_custom_target(c01_jetson ALL DEPENDS ${C01_JETSON_OBJ})
else()
    message(WARNING "clang++ não encontrado: variante Jetson desligada")
endif()

# ---- Testes --------------------------------------------------------------
# Resultado: roda o programa e confere a média esperada e o "OK".
# Média à mão: soma das contagens = 16 x 7300 + 40 x (0 + ... + 15) = 121600;
# o pixel 11 vai de 7740 para 8100 (+360) -> 121960; média 7622,5;
# 7622,5 x 0,04 - 273,15 = 31,75 °C.
foreach(alvo c01_comum c01_fma)
    add_test(NAME ${alvo}_resultado COMMAND ${alvo})
    set_tests_properties(${alvo}_resultado PROPERTIES
        PASS_REGULAR_EXPRESSION "media_celsius 31\\.7500.*\nOK")
endforeach()

# Instrução gerada: desassembla e confere.
set(C01_CONFERE ${CMAKE_CURRENT_SOURCE_DIR}/cmake/confere_instrucao.cmake)
find_program(C01_OBJDUMP NAMES objdump REQUIRED)
add_test(NAME c01_comum_instrucao COMMAND ${CMAKE_COMMAND}
    -DOBJDUMP=${C01_OBJDUMP} -DARQUIVO=$<TARGET_FILE:c01_comum>
    -DESPERADO=mulss,addss -DPROIBIDO=vfmadd132ss -P ${C01_CONFERE})
add_test(NAME c01_fma_instrucao COMMAND ${CMAKE_COMMAND}
    -DOBJDUMP=${C01_OBJDUMP} -DARQUIVO=$<TARGET_FILE:c01_fma>
    -DESPERADO=vfmadd132ss -DPROIBIDO=mulss -P ${C01_CONFERE})
if(C01_CLANGXX AND C01_LLVM_OBJDUMP)
    # O objdump do GNU desta máquina não lê AArch64; o llvm-objdump lê.
    add_test(NAME c01_jetson_instrucao COMMAND ${CMAKE_COMMAND}
        -DOBJDUMP=${C01_LLVM_OBJDUMP} -DARQUIVO=${C01_JETSON_OBJ}
        -DESPERADO=fmadd -DPROIBIDO=fmul -P ${C01_CONFERE})
endif()

# ---- Profiling (CPU por enquanto) ----------------------------------------
# perf stat (instruções e ciclos) em cada variante; sem permissão para o perf,
# cai para tempo de parede (cmake/perfil.cmake). O alvo da GPU (nsys) entra
# com a versão em gpu/.
find_program(C01_PERF NAMES perf)
set(C01_PERFIL ${CMAKE_CURRENT_SOURCE_DIR}/cmake/perfil.cmake)
add_custom_target(c01_profile
    COMMAND ${CMAKE_COMMAND} -DPERF=${C01_PERF} -DPROGRAMA=$<TARGET_FILE:c01_comum> -P ${C01_PERFIL}
    COMMAND ${CMAKE_COMMAND} -DPERF=${C01_PERF} -DPROGRAMA=$<TARGET_FILE:c01_fma> -P ${C01_PERFIL}
    DEPENDS c01_comum c01_fma
    COMMENT "c01_profile: variantes de CPU"
    VERBATIM)

# ---- GPU (depois do toolkit) ---------------------------------------------
if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/gpu/CMakeLists.txt)
    include(CheckLanguage)
    check_language(CUDA)
    if(CMAKE_CUDA_COMPILER)
        add_subdirectory(gpu)
    endif()
endif()
