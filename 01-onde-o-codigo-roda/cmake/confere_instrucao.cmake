# Desassembla um binário e confere a instrução gerada para para_celsius.
#
#   cmake -DOBJDUMP=... -DARQUIVO=... -DESPERADO=mulss,addss [-DPROIBIDO=...] -P confere_instrucao.cmake
#
# ESPERADO: instruções que precisam aparecer na função (separadas por vírgula).
# PROIBIDO: instruções que não podem aparecer (separadas por vírgula), opcional.

string(REPLACE "," ";" ESPERADO "${ESPERADO}")
string(REPLACE "," ";" PROIBIDO "${PROIBIDO}")

# O objdump do GNU e o llvm-objdump chamam a opção de filtro de símbolo
# por nomes diferentes.
if(OBJDUMP MATCHES "llvm")
    set(filtro "--disassemble-symbols=_Z12para_celsiusfff")
else()
    set(filtro "--disassemble=_Z12para_celsiusfff")
endif()

execute_process(
    COMMAND "${OBJDUMP}" -d --no-show-raw-insn "${filtro}" "${ARQUIVO}"
    OUTPUT_VARIABLE saida
    RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "objdump falhou (${rc}) em ${ARQUIVO}")
endif()

# Só as linhas de instrução (as que têm endereço seguido de ':').
string(REGEX MATCHALL "[ \t]+[0-9a-f]+:[ \t][^\n]*" linhas "${saida}")
if(NOT linhas)
    message(FATAL_ERROR "para_celsius não encontrada em ${ARQUIVO}")
endif()
string(REPLACE ";" "\n" corpo "${linhas}")
message("== ${ARQUIVO}\n${corpo}")

foreach(instr IN LISTS ESPERADO)
    if(NOT corpo MATCHES "[ \t]${instr}[ \t\n]")
        message(FATAL_ERROR "esperava '${instr}' e não encontrei")
    endif()
endforeach()
foreach(instr IN LISTS PROIBIDO)
    if(corpo MATCHES "[ \t]${instr}[ \t\n]")
        message(FATAL_ERROR "'${instr}' não devia aparecer")
    endif()
endforeach()
string(REPLACE ";" " + " lista "${ESPERADO}")
message("OK: ${lista}")
