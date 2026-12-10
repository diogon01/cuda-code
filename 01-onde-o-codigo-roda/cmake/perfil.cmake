# Profiling de CPU de uma variante.
#
#   cmake -DPERF=<perf ou vazio> -DPROGRAMA=<executável> -P perfil.cmake
#
# Tenta `perf stat` (instruções e ciclos). Se o perf não existir ou o kernel
# não deixar (kernel.perf_event_paranoid alto, padrão do Ubuntu), cai para o
# tempo de parede com `cmake -E time`. Não mexe em configuração do sistema.

set(feito FALSE)
if(PERF)
    execute_process(
        COMMAND "${PERF}" stat -e instructions:u,cycles:u "${PROGRAMA}"
        OUTPUT_QUIET
        ERROR_VARIABLE relatorio
        RESULT_VARIABLE rc)
    if(rc EQUAL 0)
        message("${relatorio}")
        set(feito TRUE)
    else()
        message("perf stat indisponível (provável kernel.perf_event_paranoid); usando tempo de parede.")
    endif()
endif()
if(NOT feito)
    execute_process(COMMAND "${CMAKE_COMMAND}" -E time "${PROGRAMA}" OUTPUT_VARIABLE saida)
    string(REGEX MATCH "Elapsed time[^\n]*" tempo "${saida}")
    message("${PROGRAMA}: ${tempo}")
endif()
