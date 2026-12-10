// Capítulo 08: copiar sem parar a GPU (streams e memória fixada).
//
// Mesmo pipeline do capítulo 07, agora com mais cálculo por frame: a GPU
// aplica 30 passos do filtro 3x3 no mosaico de 4096x4096 (64 MiB), e a CPU
// grava o frame anterior. No capítulo 07 a cópia GPU -> CPU (~11 ms) ainda
// parava tudo. Aqui:
//
//   cap07              cópia síncrona; depois lança o cálculo e grava.
//   streams_paginavel  duas filas (streams): cópia numa, cálculo na outra,
//                      destino da cópia em memória paginável (host_vector).
//   streams_fixada     as mesmas duas filas, destino em memória fixada
//                      (universal_host_pinned_vector).
//
// Mede o tempo total, a banda da cópia paginável x fixada e quanto tempo a
// chamada de cópia segura a CPU. A sobreposição real (cópia durante o
// cálculo) é conferida na linha do tempo do Nsight Systems (c08_profile).

#include <thrust/copy.h>
#include <thrust/device_vector.h>
#include <thrust/execution_policy.h>
#include <thrust/host_vector.h>
#include <thrust/iterator/counting_iterator.h>
#include <thrust/tabulate.h>
#include <thrust/universal_vector.h>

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
constexpr long kPixels = static_cast<long>(kAltura) * kLargura;
constexpr size_t kBytes = kPixels * sizeof(float);
constexpr int kFrames = 8;
constexpr int kPassosPorFrame = 30;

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
        return (l / 64 + c / 64) % 2 ? 60.0f : 20.0f;
    }
};

using Relogio = std::chrono::steady_clock;
double ms_desde(Relogio::time_point t0) {
    return std::chrono::duration<double, std::milli>(Relogio::now() - t0).count();
}

void passo(const thrust::device_vector<float>& in, thrust::device_vector<float>& out, cudaStream_t s) {
    const Media3x3 f{Grade(thrust::raw_pointer_cast(in.data()), kAltura, kLargura)};
    cub::DeviceTransform::Transform(thrust::make_counting_iterator(0), out.begin(), static_cast<int>(kPixels), f, s);
}

double grava(const std::string& pasta, int frame, const float* dados) {
    nvtx3::scoped_range r{"CPU grava frame"};
    const auto t0 = Relogio::now();
    const std::string nome = pasta + "/frame_" + std::to_string(frame) + ".bin";
    std::FILE* f = std::fopen(nome.c_str(), "wb");
    if (!f) return -1.0;
    std::fwrite(dados, sizeof(float), kPixels, f);
    std::fclose(f);
    std::remove(nome.c_str());
    return ms_desde(t0);
}

struct Medida {
    double total_ms = 0;
    double cpu_presa_na_copia_ms = 0;  // mediana do tempo que a chamada de cópia segura a CPU
    float checagem = 0;
};

enum class Modo { cap07, streams_paginavel, streams_fixada };

template <class VetorHost>
Medida roda(Modo modo, const std::string& pasta) {
    thrust::device_vector<float> prev(kPixels), next(kPixels), buffer(kPixels);
    VetorHost h(kPixels);
    thrust::tabulate(thrust::device, prev.begin(), prev.end(), Inicial{});
    cudaStream_t calc, copia;
    cudaStreamCreate(&calc);
    cudaStreamCreate(&copia);
    cudaDeviceSynchronize();

    Medida m;
    std::vector<double> presa;
    const auto t0 = Relogio::now();
    for (int frame = 0; frame < kFrames; ++frame) {
        float* destino = thrust::raw_pointer_cast(h.data());
        const auto tc = Relogio::now();
        if (modo == Modo::cap07) {
            nvtx3::scoped_range r{"copia sincrona"};
            cudaMemcpy(destino, thrust::raw_pointer_cast(prev.data()), kBytes, cudaMemcpyDeviceToHost);
            presa.push_back(ms_desde(tc));
        } else {
            // foto do estado atual dentro da GPU (rápida), depois cópia assíncrona na fila de cópia
            cudaMemcpyAsync(thrust::raw_pointer_cast(buffer.data()), thrust::raw_pointer_cast(prev.data()), kBytes,
                            cudaMemcpyDeviceToDevice, calc);
            cudaStreamSynchronize(calc);
            nvtx3::scoped_range r{"lanca copia GPU->CPU"};
            const auto tl = Relogio::now();
            cudaMemcpyAsync(destino, thrust::raw_pointer_cast(buffer.data()), kBytes, cudaMemcpyDeviceToHost, copia);
            presa.push_back(ms_desde(tl));
        }
        {
            nvtx3::scoped_range r{"lanca passos"};
            for (int p = 0; p < kPassosPorFrame; ++p) {
                passo(prev, next, calc);
                prev.swap(next);
            }
        }
        if (modo != Modo::cap07) {
            nvtx3::scoped_range r{"espera a copia"};
            cudaStreamSynchronize(copia);
        }
        grava(pasta, frame, destino);
        nvtx3::scoped_range r{"espera o calculo"};
        cudaStreamSynchronize(calc);
    }
    m.total_ms = ms_desde(t0);
    std::sort(presa.begin(), presa.end());
    m.cpu_presa_na_copia_ms = presa[presa.size() / 2];
    m.checagem = prev[kPixels / 2 + kLargura / 2];
    cudaStreamDestroy(calc);
    cudaStreamDestroy(copia);
    return m;
}

// Banda da cópia GPU -> CPU para cada tipo de memória do lado da CPU.
template <class VetorHost>
double banda_copia_gbs() {
    thrust::device_vector<float> d(kPixels, 1.0f);
    VetorHost h(kPixels);
    float* dst = thrust::raw_pointer_cast(h.data());
    cudaMemcpy(dst, thrust::raw_pointer_cast(d.data()), kBytes, cudaMemcpyDeviceToHost);
    std::vector<double> ms;
    for (int i = 0; i < 7; ++i) {
        const auto t0 = Relogio::now();
        cudaMemcpy(dst, thrust::raw_pointer_cast(d.data()), kBytes, cudaMemcpyDeviceToHost);
        ms.push_back(ms_desde(t0));
    }
    std::sort(ms.begin(), ms.end());
    return kBytes / 1e6 / ms[ms.size() / 2];
}

}  // namespace

int main(int argc, char** argv) {
    const std::string pasta = argc > 1 ? argv[1] : ".";
    using Paginavel = thrust::host_vector<float>;
    using Fixada = thrust::universal_host_pinned_vector<float>;
    std::printf("mosaico %dx%d (%.0f MiB), %d frames, %d passos por frame\n", kAltura, kLargura,
                kBytes / 1048576.0, kFrames, kPassosPorFrame);
    std::printf("banda_copia_paginavel %.1f GB/s\n", banda_copia_gbs<Paginavel>());
    std::printf("banda_copia_fixada %.1f GB/s\n", banda_copia_gbs<Fixada>());

    roda<Paginavel>(Modo::cap07, pasta);  // aquecimento
    const Medida a = roda<Paginavel>(Modo::cap07, pasta);
    const Medida b = roda<Paginavel>(Modo::streams_paginavel, pasta);
    const Medida c = roda<Fixada>(Modo::streams_fixada, pasta);
    const cudaError_t erro = cudaGetLastError();

    std::printf("cap07              total %7.1f ms  cpu_presa_na_copia %7.3f ms\n", a.total_ms, a.cpu_presa_na_copia_ms);
    std::printf("streams_paginavel  total %7.1f ms  cpu_presa_na_copia %7.3f ms\n", b.total_ms, b.cpu_presa_na_copia_ms);
    std::printf("streams_fixada     total %7.1f ms  cpu_presa_na_copia %7.3f ms\n", c.total_ms, c.cpu_presa_na_copia_ms);
    std::printf("ganho_fixada_vs_cap07 %.2fx\n", a.total_ms / c.total_ms);
    std::printf("ganho_paginavel_vs_cap07 %.2fx\n", a.total_ms / b.total_ms);
    const bool iguais = a.checagem == b.checagem && b.checagem == c.checagem;
    std::printf("mesmo_resultado %s (%.6f)\n", iguais ? "sim" : "nao", c.checagem);
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));
    const bool ok = erro == cudaSuccess && iguais;
    std::printf(ok ? "OK\n" : "FALHOU\n");
    return ok ? 0 : 1;
}
