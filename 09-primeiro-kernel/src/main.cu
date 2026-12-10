// Capítulo 09: o primeiro kernel.
//
// Marcar os pontos quentes de um mosaico térmico (4096x4096): cada pixel acima
// de 60 °C vira 1 na máscara, os outros viram 0. É o mesmo trabalho das
// partes 1 e 2, agora escrito à mão, como uma função __global__.
//
// Quatro lançamentos do mesmo kernel, mudando só a configuração:
//   1 bloco  x 1 thread     uma thread percorre tudo
//   1 bloco  x 256 threads  um bloco só (um multiprocessador)
//   N blocos x 256 threads  blocos suficientes para um pixel por thread
// E, para comparar, thrust::transform fazendo o mesmo.

#include <thrust/count.h>
#include <thrust/device_vector.h>
#include <thrust/execution_policy.h>
#include <thrust/host_vector.h>
#include <thrust/tabulate.h>
#include <thrust/transform.h>

#include <cuda_runtime.h>

#include <algorithm>
#include <cstdio>
#include <vector>

namespace {

constexpr int kAltura = 4096;
constexpr int kLargura = 4096;
constexpr int kPixels = kAltura * kLargura;
constexpr float kLimiar = 60.0f;

struct Cena {
    __host__ __device__ float operator()(int i) const {
        const int l = i / kLargura, c = i % kLargura;
        float t = 25.0f + 0.004f * c + 0.002f * l;                       // fundo: 25 a ~49 °C
        const int dl = l - 1500, dc = c - 2500;
        if (dl * dl + dc * dc < 200 * 200) t = 75.0f - 0.0004f * (dl * dl + dc * dc);  // conexão quente
        return t;
    }
};

// O kernel: cada thread começa no seu índice global e anda de "passo" em
// "passo" (laço com passo da grade). Assim o mesmo código funciona com
// 1 thread, com 1 bloco ou com milhares de blocos.
__global__ void marca_quentes(const float* temp, unsigned char* mascara, int n, float limiar) {
    const int inicio = blockIdx.x * blockDim.x + threadIdx.x;
    const int passo = gridDim.x * blockDim.x;
    for (int i = inicio; i < n; i += passo) {
        mascara[i] = temp[i] > limiar ? 1 : 0;
    }
}

template <class F>
float mede_ms(F&& f, int repeticoes) {
    f();
    cudaDeviceSynchronize();
    cudaEvent_t a, b;
    cudaEventCreate(&a);
    cudaEventCreate(&b);
    std::vector<float> ms(repeticoes);
    for (float& t : ms) {
        cudaEventRecord(a);
        f();
        cudaEventRecord(b);
        cudaEventSynchronize(b);
        cudaEventElapsedTime(&t, a, b);
    }
    cudaEventDestroy(a);
    cudaEventDestroy(b);
    std::sort(ms.begin(), ms.end());
    return ms[repeticoes / 2];
}

}  // namespace

int main() {
    thrust::device_vector<float> temp(kPixels);
    thrust::device_vector<unsigned char> mascara(kPixels);
    thrust::tabulate(thrust::device, temp.begin(), temp.end(), Cena{});
    const float* t = thrust::raw_pointer_cast(temp.data());
    unsigned char* m = thrust::raw_pointer_cast(mascara.data());

    // Referência na CPU.
    long esperado = 0;
    for (int i = 0; i < kPixels; ++i) esperado += Cena{}(i) > kLimiar;

    int sms = 0;
    cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, 0);
    const int blocos = (kPixels + 255) / 256;

    struct Config { const char* nome; int blocos, threads, reps; };
    const Config configs[] = {
        {"1x1", 1, 1, 3},
        {"1x256", 1, 256, 5},
        {"sms_x256", sms, 256, 11},
        {"cobre_tudo_x256", blocos, 256, 11},
    };

    bool tudo_certo = true;
    float ms_um = 0, ms_tudo = 0;
    std::printf("pixels %d, limiar %.0f C, multiprocessadores %d\n", kPixels, kLimiar, sms);
    std::printf("config               blocos   threads_total      ms   quentes\n");
    for (const Config& c : configs) {
        thrust::fill(mascara.begin(), mascara.end(), 0);
        const float ms = mede_ms([&] { marca_quentes<<<c.blocos, c.threads>>>(t, m, kPixels, kLimiar); }, c.reps);
        const long quentes = thrust::count(mascara.begin(), mascara.end(), 1);
        tudo_certo = tudo_certo && quentes == esperado;
        if (c.blocos == 1 && c.threads == 1) ms_um = ms;
        if (c.blocos == blocos) ms_tudo = ms;
        std::printf("%-18s %8d %15ld %8.3f %9ld\n", c.nome, c.blocos, static_cast<long>(c.blocos) * c.threads, ms, quentes);
    }
    const float ms_thrust = mede_ms([&] {
        thrust::transform(thrust::device, temp.begin(), temp.end(), mascara.begin(),
                          [] __device__(float x) -> unsigned char { return x > kLimiar ? 1 : 0; });
    }, 11);
    const long quentes_thrust = thrust::count(mascara.begin(), mascara.end(), 1);
    tudo_certo = tudo_certo && quentes_thrust == esperado;
    std::printf("thrust_transform                            %8.3f %9ld\n", ms_thrust, quentes_thrust);
    std::printf("esperado_cpu %ld\n", esperado);
    std::printf("ganho_cobre_tudo_vs_1x1 %.0fx\n", ms_um / ms_tudo);
    std::printf("banda_util_cobre_tudo %.1f GB/s\n", kPixels * 5.0 / 1e6 / ms_tudo);  // lê 4 B, escreve 1 B

    const cudaError_t erro = cudaDeviceSynchronize();
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));
    const bool ok = erro == cudaSuccess && tudo_certo;
    std::printf(ok ? "OK\n" : "FALHOU\n");
    return ok ? 0 : 1;
}
