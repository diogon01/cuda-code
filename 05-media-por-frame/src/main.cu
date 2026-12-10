// Capítulo 05: a temperatura média de cada frame de um lote, e o laço serial
// escondido dentro de um algoritmo paralelo.
//
// Lote de 64 frames térmicos de 640x512. Para cada frame, a média de
// temperatura (acompanhar a deriva da cena entre passadas, por exemplo o sol
// esquentando a estrutura). É uma soma por segmento: 64 segmentos de 327.680
// pixels.
//
// Três versões:
//   serial_no_paralelo  tabulate sobre os 64 frames; cada thread soma o seu
//                       frame inteiro num laço for. Só 64 threads trabalham.
//   reduce_by_key       chave = número do frame, guardada num vetor com uma
//                       chave por pixel. Paralelo, mas lê as chaves também.
//   cub_tamanho_fixo    cub::DeviceSegmentedReduce::Sum com tamanho de
//                       segmento fixo: paralelo e sem chave nenhuma.
//
// Mede tempo, banda útil (bytes de temperatura lidos por segundo) contra o
// pico teórico da placa, e o erro de cada versão contra uma soma em double.

#include <thrust/execution_policy.h>
#include <thrust/iterator/discard_iterator.h>
#include <thrust/reduce.h>
#include <thrust/tabulate.h>
#include <thrust/universal_vector.h>

#include <cub/device/device_segmented_reduce.cuh>
#include <cuda_runtime.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

namespace {

constexpr int kFrames = 64;
constexpr int kAltura = 512;
constexpr int kLargura = 640;
constexpr int kPorFrame = kAltura * kLargura;  // 327.680 pixels
constexpr long kPixels = static_cast<long>(kFrames) * kPorFrame;
constexpr int kRepeticoes = 10;

// Cena que esquenta devagar entre passadas (+0,05 °C por frame), com um
// gradiente na imagem e um componente quente que cresce com o frame.
struct Cena {
    __host__ __device__ float operator()(long i) const {
        const int f = static_cast<int>(i / kPorFrame);
        const int p = static_cast<int>(i % kPorFrame);
        const int l = p / kLargura, c = p % kLargura;
        float t = 18.0f + 0.05f * f + 0.01f * c + 0.003f * l;
        if (l >= 100 && l < 140 && c >= 200 && c < 200 + 2 * f) t = 70.0f;
        return t;
    }
};

using VetorF = thrust::universal_vector<float>;
using VetorI = thrust::universal_vector<int>;

void serial_no_paralelo(const VetorF& temp, VetorF& somas) {
    const float* p = thrust::raw_pointer_cast(temp.data());
    thrust::tabulate(thrust::device, somas.begin(), somas.end(), [p] __device__(int frame) {
        float soma = 0.0f;
        for (int i = 0; i < kPorFrame; ++i) {
            soma += p[static_cast<long>(frame) * kPorFrame + i];
        }
        return soma;
    });
}

void por_chave(const VetorI& chaves, const VetorF& temp, VetorF& somas) {
    thrust::reduce_by_key(thrust::device, chaves.begin(), chaves.end(), temp.begin(),
                          thrust::make_discard_iterator(), somas.begin());
}

struct Cub {
    thrust::universal_vector<unsigned char> tmp;
    void operator()(const VetorF& temp, VetorF& somas) {
        const float* in = thrust::raw_pointer_cast(temp.data());
        float* out = thrust::raw_pointer_cast(somas.data());
        size_t bytes = 0;
        cub::DeviceSegmentedReduce::Sum(nullptr, bytes, in, out, kFrames, kPorFrame);
        if (tmp.size() < bytes) tmp.resize(bytes);
        cub::DeviceSegmentedReduce::Sum(thrust::raw_pointer_cast(tmp.data()), bytes, in, out, kFrames, kPorFrame);
    }
};

template <class F>
float mede_ms(F&& f) {
    f();
    cudaDeviceSynchronize();
    cudaEvent_t ini, fim;
    cudaEventCreate(&ini);
    cudaEventCreate(&fim);
    std::vector<float> ms(kRepeticoes);
    for (float& t : ms) {
        cudaEventRecord(ini);
        f();
        cudaEventRecord(fim);
        cudaEventSynchronize(fim);
        cudaEventElapsedTime(&t, ini, fim);
    }
    cudaEventDestroy(ini);
    cudaEventDestroy(fim);
    std::sort(ms.begin(), ms.end());
    return ms[kRepeticoes / 2];
}

double pico_teorico_gbs() {
    int clock_khz = 0, barramento_bits = 0;
    cudaDeviceGetAttribute(&clock_khz, cudaDevAttrMemoryClockRate, 0);
    cudaDeviceGetAttribute(&barramento_bits, cudaDevAttrGlobalMemoryBusWidth, 0);
    return 2.0 * clock_khz * 1e3 * barramento_bits / 8.0 / 1e9;
}

}  // namespace

int main() {
    VetorF temp(kPixels);
    VetorI chaves(kPixels);
    thrust::tabulate(thrust::device, temp.begin(), temp.end(), Cena{});
    thrust::tabulate(thrust::device, chaves.begin(), chaves.end(),
                     [] __device__(long i) { return static_cast<int>(i / kPorFrame); });
    VetorF s_serial(kFrames), s_chave(kFrames), s_cub(kFrames);
    Cub cub_op;
    cudaDeviceSynchronize();

    const float t_serial = mede_ms([&] { serial_no_paralelo(temp, s_serial); });
    const float t_chave = mede_ms([&] { por_chave(chaves, temp, s_chave); });
    const float t_cub = mede_ms([&] { cub_op(temp, s_cub); });
    const cudaError_t erro = cudaDeviceSynchronize();

    // Referência: soma em double na CPU, a partir da mesma cena.
    double erro_serial = 0, erro_chave = 0, erro_cub = 0;
    double media_f0 = 0, media_f63 = 0;
    for (int f = 0; f < kFrames; ++f) {
        double ref = 0;
        for (int i = 0; i < kPorFrame; ++i) ref += Cena{}(static_cast<long>(f) * kPorFrame + i);
        const double media = ref / kPorFrame;
        if (f == 0) media_f0 = media;
        if (f == kFrames - 1) media_f63 = media;
        erro_serial = std::max(erro_serial, std::fabs(s_serial[f] / kPorFrame - media));
        erro_chave = std::max(erro_chave, std::fabs(s_chave[f] / kPorFrame - media));
        erro_cub = std::max(erro_cub, std::fabs(s_cub[f] / kPorFrame - media));
    }

    const double gb = static_cast<double>(kPixels) * sizeof(float) / 1e9;  // temperatura lida
    const double pico = pico_teorico_gbs();
    auto banda = [&](float ms) { return gb / (ms * 1e-3); };

    std::printf("pixels %ld (%d frames de %d)\n", kPixels, kFrames, kPorFrame);
    std::printf("media_frame0 %.4f media_frame63 %.4f\n", media_f0, media_f63);
    std::printf("pico_teorico_GBs %.1f\n", pico);
    std::printf("versao              ms        GBs_uteis  pct_pico  erro_media_C\n");
    std::printf("serial_no_paralelo  %8.3f  %9.1f  %7.1f%%  %.2e\n", t_serial, banda(t_serial), 100 * banda(t_serial) / pico, erro_serial);
    std::printf("reduce_by_key       %8.3f  %9.1f  %7.1f%%  %.2e\n", t_chave, banda(t_chave), 100 * banda(t_chave) / pico, erro_chave);
    std::printf("cub_tamanho_fixo    %8.3f  %9.1f  %7.1f%%  %.2e\n", t_cub, banda(t_cub), 100 * banda(t_cub) / pico, erro_cub);
    std::printf("ganho_cub_vs_serial %.1fx\n", t_serial / t_cub);
    std::printf("ganho_cub_vs_chave %.2fx\n", t_chave / t_cub);
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));

    const bool ok = erro == cudaSuccess && erro_chave < 1e-2 && erro_cub < 1e-2 && erro_serial < 1.0;
    std::printf(ok ? "OK\n" : "FALHOU\n");
    return ok ? 0 : 1;
}
