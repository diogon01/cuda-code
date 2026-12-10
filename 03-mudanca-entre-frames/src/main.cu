// Capítulo 03: a maior mudança entre dois frames térmicos, sem vetor no meio.
//
// Pergunta de inspeção: entre a passada anterior e a atual, qual foi a maior
// variação de temperatura em algum pixel? Um componente que esquenta de
// repente aparece aí.
//
// Três versões do mesmo cálculo, max |atual - anterior|:
//   ingenua        transform grava |a-b| num vetor novo (alocado a cada
//                  chamada) e reduce lê esse vetor de volta
//   ingenua_buffer igual, mas reaproveitando o vetor do meio (sem alocar)
//   fundida        transform_reduce: calcula |a-b| e já compara, sem gravar
//
// Lote: 64 frames de 640x512 (20.971.520 pixels, 80 MiB por buffer).

#include <thrust/execution_policy.h>
#include <thrust/fill.h>
#include <thrust/functional.h>
#include <thrust/iterator/zip_iterator.h>
#include <thrust/reduce.h>
#include <thrust/tabulate.h>
#include <thrust/transform.h>
#include <thrust/transform_reduce.h>
#include <thrust/tuple.h>
#include <thrust/universal_vector.h>

#include <cuda_runtime.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

namespace {

constexpr int kLargura = 640;
constexpr int kAltura = 512;
constexpr int kFrames = 64;
constexpr long kPixels = static_cast<long>(kLargura) * kAltura * kFrames;
constexpr float kSalto = 12.5f;   // aquecimento súbito do componente, em °C
// Maior mudança esperada: o salto mais a oscilação de 0,25 °C do fundo, que
// também cai em metade dos pixels do componente.
constexpr float kMudancaMaxima = kSalto + 0.25f;
constexpr int kRepeticoes = 20;

// Passada anterior: fundo de 20 a ~32 °C, padrão suave e determinístico.
struct FrameAnterior {
    __host__ __device__ float operator()(long i) const {
        const int x = static_cast<int>(i % kLargura);
        const int y = static_cast<int>((i / kLargura) % kAltura);
        return 20.0f + 0.01f * static_cast<float>(x) + 0.005f * static_cast<float>(y);
    }
};

// Passada atual: o fundo muda no máximo 0,25 °C; um componente de 32x32
// pixels no frame 37 esquenta kSalto.
struct FrameAtual {
    __host__ __device__ float operator()(long i) const {
        const int x = static_cast<int>(i % kLargura);
        const int y = static_cast<int>((i / kLargura) % kAltura);
        const int f = static_cast<int>(i / (static_cast<long>(kLargura) * kAltura));
        float t = FrameAnterior{}(i) + 0.25f * static_cast<float>((x + y) % 2);
        if (f == 37 && x >= 400 && x < 432 && y >= 200 && y < 232) t += kSalto;
        return t;
    }
};

struct DiferencaAbs {
    __host__ __device__ float operator()(float a, float b) const { return fabsf(a - b); }
};

// Mesma conta, recebendo o par (a, b) de um zip_iterator.
struct DiferencaAbsPar {
    template <class Par>
    __host__ __device__ float operator()(const Par& p) const {
        return fabsf(thrust::get<0>(p) - thrust::get<1>(p));
    }
};

using Vetor = thrust::universal_vector<float>;

float ingenua(const Vetor& a, const Vetor& b) {
    Vetor diferenca(a.size());  // o vetor do meio, alocado a cada chamada
    thrust::transform(thrust::device, a.begin(), a.end(), b.begin(), diferenca.begin(), DiferencaAbs{});
    return thrust::reduce(thrust::device, diferenca.begin(), diferenca.end(), 0.0f, thrust::maximum<float>{});
}

float ingenua_buffer(const Vetor& a, const Vetor& b, Vetor& diferenca) {
    thrust::transform(thrust::device, a.begin(), a.end(), b.begin(), diferenca.begin(), DiferencaAbs{});
    return thrust::reduce(thrust::device, diferenca.begin(), diferenca.end(), 0.0f, thrust::maximum<float>{});
}

float fundida(const Vetor& a, const Vetor& b) {
    auto inicio = thrust::make_zip_iterator(a.begin(), b.begin());
    auto fim = thrust::make_zip_iterator(a.end(), b.end());
    return thrust::transform_reduce(thrust::device, inicio, fim, DiferencaAbsPar{}, 0.0f, thrust::maximum<float>{});
}

// Mediana de kRepeticoes execuções, em ms, depois de uma de aquecimento.
template <class F>
float mede(F&& f, float& resultado) {
    resultado = f();
    cudaEvent_t ini, fim;
    cudaEventCreate(&ini);
    cudaEventCreate(&fim);
    std::vector<float> ms(kRepeticoes);
    for (float& t : ms) {
        cudaEventRecord(ini);
        resultado = f();
        cudaEventRecord(fim);
        cudaEventSynchronize(fim);
        cudaEventElapsedTime(&t, ini, fim);
    }
    cudaEventDestroy(ini);
    cudaEventDestroy(fim);
    std::sort(ms.begin(), ms.end());
    return ms[kRepeticoes / 2];
}

}  // namespace

int main() {
    Vetor anterior(kPixels), atual(kPixels), buffer(kPixels);
    // Os frames nascem na GPU (tabulate com thrust::device): nada de migração
    // da CPU para a GPU durante a medição.
    thrust::tabulate(thrust::device, anterior.begin(), anterior.end(), FrameAnterior{});
    thrust::tabulate(thrust::device, atual.begin(), atual.end(), FrameAtual{});
    thrust::fill(thrust::device, buffer.begin(), buffer.end(), 0.0f);
    cudaDeviceSynchronize();

    float r_ing = 0, r_buf = 0, r_fun = 0;
    const float t_ing = mede([&] { return ingenua(anterior, atual); }, r_ing);
    const float t_buf = mede([&] { return ingenua_buffer(anterior, atual, buffer); }, r_buf);
    const float t_fun = mede([&] { return fundida(anterior, atual); }, r_fun);

    const double mib = static_cast<double>(kPixels) * sizeof(float) / (1024.0 * 1024.0);
    // Tráfego de memória esperado: ingênua lê a e b, grava e relê |a-b| (4n);
    // fundida só lê a e b (2n).
    auto gbs = [](double bytes, float ms) { return bytes / (ms * 1e-3) / 1e9; };
    const double n_bytes = static_cast<double>(kPixels) * sizeof(float);

    std::printf("pixels %ld (%d frames %dx%d, %.0f MiB por buffer)\n", kPixels, kFrames, kLargura, kAltura, mib);
    std::printf("versao          max_mudanca  ms_mediana  trafego  GB/s_efetivos\n");
    std::printf("ingenua         %10.4f  %10.3f  4n       %8.1f\n", r_ing, t_ing, gbs(4 * n_bytes, t_ing));
    std::printf("ingenua_buffer  %10.4f  %10.3f  4n       %8.1f\n", r_buf, t_buf, gbs(4 * n_bytes, t_buf));
    std::printf("fundida         %10.4f  %10.3f  2n       %8.1f\n", r_fun, t_fun, gbs(2 * n_bytes, t_fun));
    std::printf("ganho_fundida_vs_ingenua %.2fx\n", t_ing / t_fun);
    std::printf("ganho_fundida_vs_buffer %.2fx\n", t_buf / t_fun);

    const cudaError_t erro = cudaGetLastError();
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));
    const bool iguais = (r_ing == r_buf) && (r_buf == r_fun);
    const bool certo = std::fabs(r_fun - kMudancaMaxima) < 1e-3f;
    std::printf("esperado %.4f\n", kMudancaMaxima);
    std::printf("versoes_iguais %s\n", iguais ? "sim" : "nao");
    if (erro != cudaSuccess || !iguais || !certo) {
        std::printf("FALHOU\n");
        return 1;
    }
    std::printf("OK\n");
    return 0;
}
