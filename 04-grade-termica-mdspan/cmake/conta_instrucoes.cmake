# Conta as instruções SASS dos três kernels do filtro (manual, mdspan fixo e
# mdspan dinâmico) e confere duas coisas medidas em 2026-12-10:
#   - o mdspan com dimensões fixas gera praticamente o mesmo código que o
#     índice manual (diferença de até 5 %);
#   - o mdspan com dimensões em tempo de execução gera mais instruções.
#
#   cmake -DCUOBJDUMP=... -DARQUIVO=... -P conta_instrucoes.cmake

execute_process(COMMAND "${CUOBJDUMP}" -sass "${ARQUIVO}" OUTPUT_VARIABLE texto RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cuobjdump falhou (${rc})")
endif()

# Percorre o desassemblado função por função ("Function : <nome>").
set(resto "${texto}")
while(TRUE)
    string(FIND "${resto}" "Function : " ini)
    if(ini EQUAL -1)
        break()
    endif()
    math(EXPR ini "${ini} + 11")
    string(SUBSTRING "${resto}" ${ini} -1 resto)
    string(FIND "${resto}" "Function : " prox)
    if(prox EQUAL -1)
        set(f "${resto}")
    else()
        string(SUBSTRING "${resto}" 0 ${prox} f)
    endif()
    string(REGEX MATCH "^[^\n]*" nome "${f}")
    if(NOT nome MATCHES "Media")
        continue()
    endif()
    # Uma instrução por endereço /*xxxx*/ seguido de opcode ou predicado.
    string(REGEX MATCHALL "/\\*[0-9a-f][0-9a-f][0-9a-f][0-9a-f]\\*/ +[@A-Z]" instr "${f}")
    list(LENGTH instr n)
    if(nome MATCHES "MediaManual")
        set(n_manual ${n})
    elseif(nome MATCHES "extentsIiJLm64ELm512ELm640E")
        set(n_fixo ${n})
    else()
        set(n_dinamico ${n})
    endif()
endwhile()

message("instrucoes_sass manual=${n_manual} mdspan_fixo=${n_fixo} mdspan_dinamico=${n_dinamico}")
if(NOT n_manual OR NOT n_fixo OR NOT n_dinamico)
    message(FATAL_ERROR "não achei os três kernels no SASS")
endif()
math(EXPR limite "${n_manual} * 105 / 100")
if(n_fixo GREATER limite)
    message(FATAL_ERROR "mdspan fixo passou de 5 % acima do manual")
endif()
if(NOT n_dinamico GREATER n_fixo)
    message(FATAL_ERROR "esperava mais instruções no mdspan dinâmico")
endif()
message("OK")
