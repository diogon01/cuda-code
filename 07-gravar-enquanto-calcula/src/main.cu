// Capítulo 07: gravar enquanto a GPU calcula.
//
// Pipeline de inspeção: a cada frame, a GPU aplica alguns passos de um filtro
// de suavização (média 3x3) no mosaico térmico, e a CPU grava em disco o
// resultado anterior (o registro da missão). Duas versões:
//
//   sincrona   thrust::tabulate: cada chamada só volta quando a GPU termina.
//              A CPU grava, depois a GPU calcula, depois a CPU grava...
//   sobreposta cub::DeviceTransform::Transform: a chamada só enfileira o
//              trabalho e volta na hora. A CPU grava o frame anterior
//              enquanto a GPU calcula o próximo, e só então espera
//              (cudaDeviceSynchronize).
//
// Também mede a "mentira do cronômetro": o tempo que a CPU vê numa chamada
// assíncrona sem sincronizar.
//
// Uso: c07_gravar <pasta_de_saida>

#include <thrust/copy.h>
#include <thrust/device_vector.h>
#include <thrust/execution_policy.h>
#include <thrust/host_vector.h>
#include <thrust/iterator/counting_iterator.h>
#include <thrust/tabulate.h>

#include <cub/device/device_transform.cuh>
#include <cuda/std/mdspan>
#include <cuda_runtime.h>
#include <nvtx3/nvtx3.hpp>

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <string>
#include <vector>

namespace {

constexpr int kAltura = 4096;
constexpr int kLargura = 4096;
constexpr long kPixels = static_cast<long>(kAltura) * kLargura;  // 64 MiB em float
constexpr int kFrames = 8;
constexpr int kPassosPorFrame = 12;

using Grade = cuda::std::mdspan<const float, cuda::std::dextents<int, 2>>;

struct Media3x3 {
    Grade in;
    __host__ __device__ float operator()(int id) const {
        const int l = id / in.extent(1), c = id % in.extent(1);
        if (l == 0 || c == 0 || l == in.extent(0) - 1 || c == in.extent(1) - 1) return in(l, c);
        float s = 0.0f;
        for (int dl = -1; dl <= 1; ++dl)
            for (int dc = -1; dc <= 1; ++dc) s += in(l + dl, c + dc);
        return s / 9.0f;
    }
};

struct Inicial {
    __host__ __device__ float operator()(int i) const {
        const int l = i / kLargura, c = i % kLargura;
        return (l / 64 + c / 64) % 2 ? 60.0f : 20.0f;  // tabuleiro quente/frio
    }
};

using Relogio = std::chrono::steady_clock;
double ms_desde(Relogio::time_point t0) {
    return std::chrono::duration<double, std::milli>(Relogio::now() - t0).count();
}

Media3x3 filtro(const thrust::device_vector<float>& v) {
    return Media3x3{Grade(thrust::raw_pointer_cast(v.data()), kAltura, kLargura)};
}

void passo_sincrono(const thrust::device_vector<float>& in, thrust::device_vector<float>& out) {
    thrust::tabulate(thrust::device, out.begin(), out.end(), filtro(in));
}

void passo_assincrono(const thrust::device_vector<float>& in, thrust::device_vector<float>& out) {
    cub::DeviceTransform::Transform(thrust::make_counting_iterator(0), out.begin(),
                                    static_cast<int>(kPixels), filtro(in));
}

// A parte da CPU: gravar o frame no registro da missão.
double grava(const std::string& pasta, int frame, const thrust::host_vector<float>& h) {
    nvtx3::scoped_range r{"CPU grava frame"};
    const auto t0 = Relogio::now();
    const std::string nome = pasta + "/frame_" + std::to_string(frame) + ".bin";
    std::FILE* f = std::fopen(nome.c_str(), "wb");
    if (!f) return -1.0;
    std::fwrite(h.data(), sizeof(float), h.size(), f);
    std::fclose(f);
    std::remove(nome.c_str());  // não deixa 512 MB no disco
    return ms_desde(t0);
}

struct Medida {
    double total_ms = 0, grava_ms = 0, copia_ms = 0, gpu_ms = 0;
    float checagem = 0;
};

template <bool Sobrepoe>
Medida roda(const std::string& pasta) {
    thrust::device_vector<float> prev(kPixels), next(kPixels);
    thrust::host_vector<float> h(kPixels);
    thrust::tabulate(thrust::device, prev.begin(), prev.end(), Inicial{});
    cudaDeviceSynchronize();

    Medida m;
    std::vector<double> gravacoes, copias, gpus;
    const auto t0 = Relogio::now();
    for (int frame = 0; frame < kFrames; ++frame) {
        {
            nvtx3::scoped_range r{"copia GPU->CPU"};
            const auto tc = Relogio::now();
            thrust::copy(prev.begin(), prev.end(), h.begin());
            copias.push_back(ms_desde(tc));
        }
        if constexpr (Sobrepoe) {
            {
                nvtx3::scoped_range r{"lanca passos (volta na hora)"};
                for (int p = 0; p < kPassosPorFrame; ++p) {
                    passo_assincrono(prev, next);
                    prev.swap(next);
                }
            }
            gravacoes.push_back(grava(pasta, frame, h));  // enquanto a GPU calcula
            nvtx3::scoped_range r{"espera a GPU"};
            cudaDeviceSynchronize();
        } else {
            gravacoes.push_back(grava(pasta, frame, h));
            const auto tp = Relogio::now();
            nvtx3::scoped_range r{"passos sincronos"};
            for (int p = 0; p < kPassosPorFrame; ++p) {
                passo_sincrono(prev, next);
                prev.swap(next);
            }
            gpus.push_back(ms_desde(tp));
        }
    }
    m.total_ms = ms_desde(t0);
    std::sort(gravacoes.begin(), gravacoes.end());
    m.grava_ms = gravacoes[gravacoes.size() / 2];
    std::sort(copias.begin(), copias.end());
    m.copia_ms = copias[copias.size() / 2];
    if (!gpus.empty()) {
        std::sort(gpus.begin(), gpus.end());
        m.gpu_ms = gpus[gpus.size() / 2];
    }
    m.checagem = prev[kPixels / 2 + kLargura / 2];
    return m;
}

// Quanto tempo a CPU "vê" em uma chamada, com e sem esperar a GPU.
void mentira_do_cronometro() {
    thrust::device_vector<float> a(kPixels, 15.0f), b(kPixels);
    passo_assincrono(a, b);
    cudaDeviceSynchronize();
    auto t0 = Relogio::now();
    passo_assincrono(a, b);
    const double so_lanca = ms_desde(t0);
    cudaDeviceSynchronize();
    t0 = Relogio::now();
    passo_assincrono(a, b);
    cudaDeviceSynchronize();
    const double com_espera = ms_desde(t0);
    t0 = Relogio::now();
    passo_sincrono(a, b);
    const double thrust_ms = ms_desde(t0);
    std::printf("cronometro_cub_sem_esperar %.3f ms\n", so_lanca);
    std::printf("cronometro_cub_com_espera %.3f ms\n", com_espera);
    std::printf("cronometro_thrust %.3f ms\n", thrust_ms);
}

}  // namespace

int main(int argc, char** argv) {
    const std::string pasta = argc > 1 ? argv[1] : ".";
    std::printf("mosaico %dx%d (%.0f MiB), %d frames, %d passos por frame\n", kAltura, kLargura,
                kPixels * sizeof(float) / 1048576.0, kFrames, kPassosPorFrame);
    mentira_do_cronometro();
    roda<false>(pasta);  // aquecimento (disco, alocador)
    const Medida s = roda<false>(pasta);
    const Medida o = roda<true>(pasta);
    const cudaError_t erro = cudaGetLastError();

    std::printf("por_frame copia %.1f ms  gravacao %.1f ms  gpu_%d_passos %.1f ms\n", s.copia_ms, s.grava_ms,
                kPassosPorFrame, s.gpu_ms);
    const double limite = (s.copia_ms + s.grava_ms + s.gpu_ms) / (s.copia_ms + std::max(s.grava_ms, s.gpu_ms));
    std::printf("ganho_maximo_esperado %.2fx (a sobreposicao esconde o menor entre gravar e calcular)\n", limite);
    std::printf("sincrona   total %8.1f ms  gravacao_por_frame %6.1f ms\n", s.total_ms, s.grava_ms);
    std::printf("sobreposta total %8.1f ms  gravacao_por_frame %6.1f ms\n", o.total_ms, o.grava_ms);
    std::printf("ganho %.2fx\n", s.total_ms / o.total_ms);
    std::printf("mesmo_resultado %s (%.6f)\n", s.checagem == o.checagem ? "sim" : "nao", o.checagem);
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));
    const bool ok = erro == cudaSuccess && s.checagem == o.checagem && s.grava_ms >= 0 && o.grava_ms >= 0;
    std::printf(ok ? "OK\n" : "FALHOU\n");
    return ok ? 0 : 1;
}
