// Capítulo 06: onde os dados moram.
//
// Laço típico de inspeção: a GPU processa o frame térmico várias vezes
// (filtro de média 3x3, um passo por iteração) e, de tempos em tempos, a CPU
// lê o resultado para a telemetria (aqui, achar o pixel mais quente).
//
// Duas versões do mesmo laço:
//   universal  thrust::universal_vector: um vetor que existe nos dois espaços
//              de memória e migra sozinho para quem o acessa.
//   explicito  thrust::device_vector para a GPU trabalhar e um
//              thrust::host_vector para a CPU ler; a cópia GPU -> CPU é
//              escrita no código, e só nesse sentido.
//
// Mede o tempo de cada passo da GPU, o tempo da leitura da CPU e o da cópia.

#include <thrust/copy.h>
#include <thrust/device_vector.h>
#include <thrust/execution_policy.h>
#include <thrust/host_vector.h>
#include <thrust/tabulate.h>
#include <thrust/universal_vector.h>

#include <cuda/std/mdspan>
#include <cuda_runtime.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <vector>

namespace {

constexpr int kAltura = 4096;   // mosaico de frames: 16 MiP, 64 MiB em float
constexpr int kLargura = 4096;
constexpr long kPixels = static_cast<long>(kAltura) * kLargura;
constexpr int kLeituras = 3;    // vezes que a CPU lê
constexpr int kPassos = 3;      // passos da GPU entre duas leituras

using Grade = cuda::std::mdspan<const float, cuda::std::dextents<int, 2>>;

struct Inicial {
    __host__ __device__ float operator()(long i) const {
        const int l = static_cast<int>(i / kLargura), c = static_cast<int>(i % kLargura);
        float t = 20.0f + 0.001f * c;
        if (l >= 2000 && l < 2100 && c >= 1000 && c < 1100) t = 80.0f;  // componente quente
        return t;
    }
};

struct Media3x3 {
    Grade in;
    __host__ __device__ float operator()(long id) const {
        const int l = static_cast<int>(id / in.extent(1)), c = static_cast<int>(id % in.extent(1));
        if (l == 0 || c == 0 || l == in.extent(0) - 1 || c == in.extent(1) - 1) return in(l, c);
        float s = 0.0f;
        for (int dl = -1; dl <= 1; ++dl)
            for (int dc = -1; dc <= 1; ++dc) s += in(l + dl, c + dc);
        return s / 9.0f;
    }
};

using Relogio = std::chrono::steady_clock;
double ms_desde(Relogio::time_point t0) {
    return std::chrono::duration<double, std::milli>(Relogio::now() - t0).count();
}

// Um passo do filtro na GPU, sincronizado para medir o tempo real.
template <class Vetor>
double passo_gpu(const Vetor& prev, Vetor& next) {
    const auto t0 = Relogio::now();
    const Grade g(thrust::raw_pointer_cast(prev.data()), kAltura, kLargura);
    thrust::tabulate(thrust::device, next.begin(), next.end(), Media3x3{g});
    cudaDeviceSynchronize();
    return ms_desde(t0);
}

// A telemetria da CPU: varre o frame e acha o pixel mais quente.
float maximo_na_cpu(const float* p) {
    float m = -1e30f;
    for (long i = 0; i < kPixels; ++i) m = std::max(m, p[i]);
    return m;
}

struct Resultado {
    std::vector<double> ms_passo_apos_leitura;  // 1º passo da GPU depois de a CPU ler
    std::vector<double> ms_passo_normal;        // demais passos
    std::vector<double> ms_leitura_cpu;         // inclui a cópia, na versão explícita
    std::vector<double> ms_copia;               // só na versão explícita
    float ultimo_maximo = 0.0f;
};

Resultado roda_universal() {
    Resultado r;
    thrust::universal_vector<float> prev(kPixels), next(kPixels);
    thrust::tabulate(thrust::device, prev.begin(), prev.end(), Inicial{});
    cudaDeviceSynchronize();
    passo_gpu(prev, next);  // aquecimento
    for (int leitura = 0; leitura < kLeituras; ++leitura) {
        const auto t0 = Relogio::now();
        r.ultimo_maximo = maximo_na_cpu(thrust::raw_pointer_cast(prev.data()));
        r.ms_leitura_cpu.push_back(ms_desde(t0));
        for (int p = 0; p < kPassos; ++p) {
            const double ms = passo_gpu(prev, next);
            (p == 0 ? r.ms_passo_apos_leitura : r.ms_passo_normal).push_back(ms);
            prev.swap(next);
        }
    }
    return r;
}

Resultado roda_explicito() {
    Resultado r;
    thrust::device_vector<float> prev(kPixels), next(kPixels);
    thrust::host_vector<float> na_cpu(kPixels);
    thrust::tabulate(thrust::device, prev.begin(), prev.end(), Inicial{});
    cudaDeviceSynchronize();
    passo_gpu(prev, next);  // aquecimento
    for (int leitura = 0; leitura < kLeituras; ++leitura) {
        const auto t0 = Relogio::now();
        thrust::copy(prev.begin(), prev.end(), na_cpu.begin());  // GPU -> CPU, explícito
        r.ms_copia.push_back(ms_desde(t0));
        r.ultimo_maximo = maximo_na_cpu(na_cpu.data());
        r.ms_leitura_cpu.push_back(ms_desde(t0));
        for (int p = 0; p < kPassos; ++p) {
            const double ms = passo_gpu(prev, next);
            (p == 0 ? r.ms_passo_apos_leitura : r.ms_passo_normal).push_back(ms);
            prev.swap(next);
        }
    }
    return r;
}

double mediana(std::vector<double> v) {
    std::sort(v.begin(), v.end());
    return v[v.size() / 2];
}

void imprime(const char* nome, const Resultado& r) {
    std::printf("%-10s passo_gpu_normal %8.3f ms  passo_gpu_apos_leitura %8.3f ms  leitura_cpu %8.3f ms",
                nome, mediana(r.ms_passo_normal), mediana(r.ms_passo_apos_leitura), mediana(r.ms_leitura_cpu));
    if (!r.ms_copia.empty()) std::printf("  copia %7.3f ms", mediana(r.ms_copia));
    std::printf("  maximo %.4f\n", r.ultimo_maximo);
}

}  // namespace

int main() {
    std::printf("pixels %ld (%dx%d, %.0f MiB por buffer)\n", kPixels, kAltura, kLargura,
                kPixels * sizeof(float) / 1048576.0);
    const Resultado u = roda_universal();
    const Resultado e = roda_explicito();
    const cudaError_t erro = cudaGetLastError();

    imprime("universal", u);
    imprime("explicito", e);
    const double mb = kPixels * sizeof(float) / 1e6;  // MB; MB/ms = GB/s
    std::printf("razao_passo_apos_leitura_universal %.1fx\n",
                mediana(u.ms_passo_apos_leitura) / mediana(u.ms_passo_normal));
    std::printf("razao_passo_apos_leitura_explicito %.2fx\n",
                mediana(e.ms_passo_apos_leitura) / mediana(e.ms_passo_normal));
    std::printf("banda_copia_gpu_cpu %.1f GB/s\n", mb / mediana(e.ms_copia));
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));

    // As duas versões fazem as mesmas contas: o máximo lido pela CPU tem de bater.
    const bool ok = erro == cudaSuccess && u.ultimo_maximo == e.ultimo_maximo && u.ultimo_maximo > 20.0f;
    std::printf(ok ? "OK\n" : "FALHOU\n");
    return ok ? 0 : 1;
}
