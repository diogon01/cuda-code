# Confere a instrução que a GPU recebe para bruto * ganho + offset.
#
#   MODO=ptx : compila FONTE com nvcc -ptx e procura fma.rn.f32 em para_celsius
#   MODO=sass: desassembla ARQUIVO com cuobjdump -sass e procura FFMA na função
#              para_celsius do device

if(MODO STREQUAL "ptx")
    set(ptx "${CMAKE_CURRENT_BINARY_DIR}/c02_politica.ptx")
    execute_process(
        COMMAND "${NVCC}" -ptx -arch=compute_${ARCH} -std=c++20 -O2 "${FONTE}" -o "${ptx}"
        RESULT_VARIABLE rc ERROR_VARIABLE err)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "nvcc -ptx falhou:\n${err}")
    endif()
    file(READ "${ptx}" texto)
    # Corpo da função de device para_celsius (nome mangled _Z12para_celsiusfff).
    string(REGEX MATCH "_Z12para_celsiusfff\\([^{]*\\{[^}]*\\}" corpo "${texto}")
    if(NOT corpo)
        message(FATAL_ERROR "para_celsius não encontrada no PTX")
    endif()
    string(REGEX MATCHALL "[a-z]+(\\.[a-z0-9]+)+[^;\n]*;" instrucoes "${corpo}")
    string(REPLACE ";;" ";\n" lista "${instrucoes}")
    message("== PTX de para_celsius\n${lista}")
    if(NOT corpo MATCHES "fma\\.rn\\.f32")
        message(FATAL_ERROR "esperava fma.rn.f32 no PTX")
    endif()
    message("OK: fma.rn.f32")
elseif(MODO STREQUAL "sass")
    execute_process(
        COMMAND "${CUOBJDUMP}" -sass "${ARQUIVO}"
        OUTPUT_VARIABLE texto RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "cuobjdump falhou (${rc})")
    endif()
    # O ptxas não embute para_celsius (__noinline__): ela vira uma sub-rotina
    # dentro do kernel de transformação que o Thrust gerou com ParaCelsius,
    # chamada por CALL.REL e encerrada por RET.
    string(REGEX MATCH "Function : [^\n]*ParaCelsius[^\n]*" cabecalho "${texto}")
    if(NOT cabecalho)
        message(FATAL_ERROR "kernel com ParaCelsius não encontrado no SASS")
    endif()
    string(FIND "${texto}" "${cabecalho}" ini)
    string(SUBSTRING "${texto}" ${ini} -1 resto)
    string(FIND "${resto}" ".........." fim)
    string(SUBSTRING "${resto}" 0 ${fim} corpo)
    string(REGEX MATCHALL "CALL\\.REL[A-Z.]*" chamadas "${corpo}")
    list(LENGTH chamadas n_chamadas)
    # Da FFMA até o RET que fecha a sub-rotina.
    string(REGEX MATCH "/\\*[0-9a-f]+\\*/[ ]+FFMA" ancora "${corpo}")
    if(NOT ancora)
        message(FATAL_ERROR "esperava FFMA no SASS do kernel")
    endif()
    string(FIND "${corpo}" "${ancora}" p_ffma)
    string(SUBSTRING "${corpo}" ${p_ffma} -1 depois)
    string(FIND "${depois}" "RET" p_ret)
    if(p_ret EQUAL -1)
        message(FATAL_ERROR "FFMA sem RET depois: não é a sub-rotina esperada")
    endif()
    math(EXPR p_fim "${p_ret} + 40")
    string(SUBSTRING "${depois}" 0 ${p_fim} sub)
    string(REGEX MATCHALL "/\\*[0-9a-f]+\\*/[ ]+[A-Z][^;]*;" linhas "${sub}")
    string(REPLACE ";;" ";\n" lista "${linhas}")
    message("== SASS sm_86, sub-rotina para_celsius (chamada ${n_chamadas} vezes no kernel)\n${lista}")
    message("OK: FFMA")
else()
    message(FATAL_ERROR "MODO deve ser ptx ou sass")
endif()
