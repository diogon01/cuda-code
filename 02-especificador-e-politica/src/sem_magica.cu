// Este arquivo NÃO compila, de propósito. O teste c02_sem_magica espera que
// o nvcc o recuse.
//
// registra_no_log() é uma função comum de C++: sem especificador, ela é
// __host__ e só existe para a CPU. para_celsius_com_log() é __device__ e
// tenta chamá-la. Não há troca "mágica" de espaço de execução: a GPU não tem
// como executar uma função que só foi compilada para a CPU.

#include <cstdio>

void registra_no_log(float celsius) {
    std::printf("%.2f\n", celsius);
}

__device__ float para_celsius_com_log(float bruto) {
    const float c = bruto * 0.04f - 273.15f;
    registra_no_log(c);  // chamada de host dentro de código de device: erro
    return c;
}

__global__ void converte(float* frame) {
    frame[threadIdx.x] = para_celsius_com_log(frame[threadIdx.x]);
}

int main() {
    return 0;
}
