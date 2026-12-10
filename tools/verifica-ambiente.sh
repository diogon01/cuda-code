#!/usr/bin/env bash
# Confere os requisitos de REQUISITOS.md e imprime as versões encontradas.
# Só lê: não instala nem muda nada.
set -u

CUDA_HOME="${CUDA_HOME:-/usr/local/cuda-13.5}"
PATH="$CUDA_HOME/bin:$PATH"
falhas=0

ok()   { printf '  ok    %-18s %s\n' "$1" "$2"; }
falta() { printf '  FALTA %-18s %s\n' "$1" "$2"; falhas=$((falhas + 1)); }
opc()  { printf '  --    %-18s %s\n' "$1" "$2"; }

echo "GPU e driver"
if command -v nvidia-smi >/dev/null && linha=$(nvidia-smi --query-gpu=name,driver_version,memory.total,compute_cap --format=csv,noheader 2>/dev/null); then
    ok "nvidia-smi" "$linha"
    driver=$(echo "$linha" | cut -d, -f2 | tr -d ' ' | cut -d. -f1)
    [ "$driver" -ge 580 ] && ok "driver >= 580" "$driver" || falta "driver >= 580" "$driver"
else
    falta "nvidia-smi" "GPU ou driver não encontrados"
fi

echo "CUDA Toolkit ($CUDA_HOME)"
for t in nvcc cuobjdump nvdisasm compute-sanitizer nsys ncu; do
    if command -v "$t" >/dev/null; then
        case "$t" in
            nvcc) v=$(nvcc --version | grep -o 'V[0-9][0-9.]*') ;;
            nsys) v=$(nsys --version 2>/dev/null | grep -o '[0-9][0-9.]*-*[0-9a-z]*' | head -1) ;;
            ncu)  v=$(ncu --version 2>/dev/null | grep -o 'Version [0-9.]*' | cut -d' ' -f2) ;;
            *)    v=$(command -v "$t") ;;
        esac
        ok "$t" "$v"
    else
        falta "$t" "instale cuda-toolkit-13-5 (REQUISITOS.md)"
    fi
done
# No CUDA 13 a CCCL mora em include/cccl/ (o nvcc acrescenta esse caminho sozinho).
cccl=""
for d in "$CUDA_HOME/include/cccl" "$CUDA_HOME/include"; do
    [ -f "$d/thrust/version.h" ] && { cccl="$d"; break; }
done
if [ -n "$cccl" ]; then
    tv=$(grep -m1 '#define THRUST_VERSION ' "$cccl/thrust/version.h" | awk '{print $3}')
    ok "CCCL (Thrust)" "THRUST_VERSION $tv em $cccl"
else
    falta "CCCL (Thrust)" "thrust/version.h não encontrado"
fi

echo "Build e medição"
command -v cmake >/dev/null && ok "cmake" "$(cmake --version | head -1 | awk '{print $3}')" || falta "cmake" "sudo apt install cmake"
command -v g++ >/dev/null && ok "g++" "$(g++ -dumpfullversion)" || falta "g++" "sudo apt install build-essential"
command -v objdump >/dev/null && ok "objdump" "$(objdump --version | head -1 | awk '{print $NF}')" || falta "objdump" "sudo apt install binutils"
command -v clang++ >/dev/null && ok "clang++" "$(clang++ -dumpversion)" || falta "clang++" "sudo apt install clang-21"
if command -v llvm-objdump >/dev/null || command -v llvm-objdump-21 >/dev/null; then ok "llvm-objdump" "presente"; else falta "llvm-objdump" "sudo apt install llvm-21"; fi
if command -v perf >/dev/null; then
    p=$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null)
    opc "perf (opcional)" "perf_event_paranoid=$p (acima de 2 bloqueia a medição de usuário)"
else
    opc "perf (opcional)" "ausente; o profiling de CPU usa tempo de parede"
fi

echo "Teste mínimo na GPU"
if command -v nvcc >/dev/null; then
    tmp=$(mktemp -d)
    cat > "$tmp/t.cu" <<'CU'
#include <cstdio>
__global__ void k(int *x) { *x = 42; }
int main() {
    int *d = nullptr, h = 0, rv = 0, dv = 0;
    if (cudaMalloc(&d, sizeof(int)) != cudaSuccess) return 2;
    k<<<1, 1>>>(d);
    cudaMemcpy(&h, d, sizeof(int), cudaMemcpyDeviceToHost);
    cudaRuntimeGetVersion(&rv);
    cudaDriverGetVersion(&dv);
    std::printf("valor=%d runtime=%d driver=%d %s\n", h, rv, dv, cudaGetErrorString(cudaGetLastError()));
    cudaFree(d);
    return h == 42 ? 0 : 1;
}
CU
    if nvcc -arch=native "$tmp/t.cu" -o "$tmp/t" 2>"$tmp/err" && saida=$("$tmp/t"); then
        ok "kernel" "$saida"
    else
        falta "kernel" "$(head -3 "$tmp/err")"
    fi
    rm -rf "$tmp"
fi

echo
if [ "$falhas" -eq 0 ]; then echo "Ambiente OK."; else echo "$falhas item(ns) faltando."; fi
exit "$falhas"
