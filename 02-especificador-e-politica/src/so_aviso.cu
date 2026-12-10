// O caso perigoso: a mesma chamada de host, mas de dentro de uma função
// __host__ __device__.
//
// Medido com nvcc 13.5.79 (veja o README): o nvcc só AVISA (#20011-D),
// compila, o programa roda sem erro de CUDA e o compute-sanitizer não acusa
// nada, mas a GPU não escreve a saída: o vetor continua com o valor inicial
// (-1). Compilar com -Werror all-warnings transforma o aviso em erro.
//
// O programa confere o próprio resultado e diz se ele está certo.

#include <thrust/execution_policy.h>
#include <thrust/transform.h>
#include <thrust/universal_vector.h>

#include <cmath>
#include <cstdio>

void registra_no_log(float celsius) {
    std::printf("log: %.2f\n", celsius);
}

struct ParaCelsiusComLog {
    __host__ __device__ float operator()(float bruto) const {
        const float c = bruto * 0.04f - 273.15f;
        registra_no_log(c);  // chamada de host dentro de __host__ __device__
        return c;
    }
};

int main() {
    constexpr int kPixels = 16;
    constexpr float kEsperado = 7300.0f * 0.04f - 273.15f;  // 18,85 °C

    thrust::universal_vector<float> bruto(kPixels, 7300.0f);
    thrust::universal_vector<float> celsius(kPixels, -1.0f);
    thrust::transform(thrust::device, bruto.begin(), bruto.end(), celsius.begin(),
                      ParaCelsiusComLog{});
    const cudaError_t erro = cudaDeviceSynchronize();

    int errados = 0;
    for (int i = 0; i < kPixels; ++i) {
        if (std::fabs(celsius[i] - kEsperado) > 1e-3f) ++errados;
    }
    std::printf("esperado %.4f\n", kEsperado);
    std::printf("gpu %.4f\n", static_cast<float>(celsius[0]));
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));
    std::printf("pixels_errados %d de %d\n", errados, kPixels);
    std::printf(errados ? "RESULTADO ERRADO\n" : "RESULTADO CERTO\n");
    return errados ? 1 : 0;
}
