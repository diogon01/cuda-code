// Capítulo 04: a grade térmica com mdspan.
//
// Filtro de média 3x3 (tira ruído do sensor) sobre um lote de frames
// térmicos. O lote é 3D: (frame, linha, coluna). Duas versões do mesmo
// filtro:
//   manual  índice achatado à mão: in[(f * altura + l) * largura + c]
//   mdspan  cuda::std::mdspan 3D:  in(f, l, c)
//
// Pergunta do capítulo: a legibilidade do mdspan custa alguma coisa? O
// programa confere que as saídas são idênticas bit a bit e mede o tempo; o
// teste c04_sass compara o código de máquina dos dois kernels.

#include <thrust/execution_policy.h>
#include <thrust/tabulate.h>
#include <thrust/universal_vector.h>

#include <cuda/std/mdspan>
#include <cuda_runtime.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <vector>

namespace {

constexpr int kFrames = 64;
constexpr int kAltura = 512;
constexpr int kLargura = 640;
constexpr long kPixels = static_cast<long>(kFrames) * kAltura * kLargura;
constexpr int kRepeticoes = 20;

// Dimensões lidas em tempo de execução (o caso comum: o tamanho vem da câmera).
using Grade = cuda::std::mdspan<const float, cuda::std::dextents<int, 3>>;
// As mesmas dimensões fixadas na compilação, como as constantes da versão manual.
using GradeFixa = cuda::std::mdspan<const float, cuda::std::extents<int, kFrames, kAltura, kLargura>>;

// Frame sintético: fundo de ~20 °C, um componente a ~65 °C e um ruído
// determinístico de +-0,4 °C (padrão xadrez misturado), para o filtro ter o
// que limpar.
struct FrameRuidoso {
    __host__ __device__ float operator()(long i) const {
        const int c = static_cast<int>(i % kLargura);
        const int l = static_cast<int>((i / kLargura) % kAltura);
        const int f = static_cast<int>(i / (static_cast<long>(kLargura) * kAltura));
        float t = 20.0f + 0.01f * c + 0.002f * f;
        if (l >= 200 && l < 260 && c >= 300 && c < 380) t = 65.0f;
        const int r = (c * 7 + l * 13 + f * 3) % 9;  // 0..8
        return t + 0.1f * static_cast<float>(r - 4);
    }
};

// Versão 1: índice achatado à mão.
struct MediaManual {
    const float* in;
    __host__ __device__ float operator()(long id) const {
        const int c = static_cast<int>(id % kLargura);
        const int l = static_cast<int>((id / kLargura) % kAltura);
        const int f = static_cast<int>(id / (static_cast<long>(kLargura) * kAltura));
        if (l == 0 || c == 0 || l == kAltura - 1 || c == kLargura - 1) {
            return in[(f * kAltura + l) * kLargura + c];
        }
        float soma = 0.0f;
        for (int dl = -1; dl <= 1; ++dl)
            for (int dc = -1; dc <= 1; ++dc)
                soma += in[(f * kAltura + (l + dl)) * kLargura + (c + dc)];
        return soma / 9.0f;
    }
};

// Versões 2 e 3: a mesma conta, indexando pela grade 3D. G é Grade
// (dimensões em tempo de execução) ou GradeFixa (dimensões na compilação).
template <class G>
struct MediaMdspan {
    G in;
    __host__ __device__ float operator()(long id) const {
        const int c = static_cast<int>(id % in.extent(2));
        const int l = static_cast<int>((id / in.extent(2)) % in.extent(1));
        const int f = static_cast<int>(id / (static_cast<long>(in.extent(2)) * in.extent(1)));
        if (l == 0 || c == 0 || l == in.extent(1) - 1 || c == in.extent(2) - 1) {
            return in(f, l, c);
        }
        float soma = 0.0f;
        for (int dl = -1; dl <= 1; ++dl)
            for (int dc = -1; dc <= 1; ++dc)
                soma += in(f, l + dl, c + dc);
        return soma / 9.0f;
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

}  // namespace

int main() {
    thrust::universal_vector<float> bruto(kPixels), saida_manual(kPixels), saida_mdspan(kPixels), saida_fixa(kPixels);
    thrust::tabulate(thrust::device, bruto.begin(), bruto.end(), FrameRuidoso{});
    cudaDeviceSynchronize();

    const float* p = thrust::raw_pointer_cast(bruto.data());
    const Grade grade(p, kFrames, kAltura, kLargura);
    const GradeFixa grade_fixa(p);

    const float t_manual = mede_ms([&] {
        thrust::tabulate(thrust::device, saida_manual.begin(), saida_manual.end(), MediaManual{p});
    });
    const float t_mdspan = mede_ms([&] {
        thrust::tabulate(thrust::device, saida_mdspan.begin(), saida_mdspan.end(), MediaMdspan<Grade>{grade});
    });
    const float t_fixa = mede_ms([&] {
        thrust::tabulate(thrust::device, saida_fixa.begin(), saida_fixa.end(), MediaMdspan<GradeFixa>{grade_fixa});
    });
    const cudaError_t erro = cudaDeviceSynchronize();

    // Comparação bit a bit e uma conferência de valor: no meio do componente
    // quente o ruído se anula na média 3x3 só em parte, então conferimos que
    // a saída ficou perto de 65 °C e que o ruído caiu.
    long diferentes = 0;
    for (long i = 0; i < kPixels; ++i) {
        const float a = saida_manual[i], b = saida_mdspan[i], c = saida_fixa[i];
        if (std::memcmp(&a, &b, sizeof a) != 0 || std::memcmp(&a, &c, sizeof a) != 0) ++diferentes;
    }
    const long meio = (static_cast<long>(10) * kAltura + 230) * kLargura + 340;  // frame 10, (230, 340)
    float amp_bruto = 0.0f, amp_filtrado = 0.0f;  // maior desvio de 65 °C dentro do componente
    for (int l = 210; l < 250; ++l)
        for (int c = 310; c < 370; ++c) {
            const long i = (static_cast<long>(10) * kAltura + l) * kLargura + c;
            amp_bruto = std::max(amp_bruto, std::abs(static_cast<float>(bruto[i]) - 65.0f));
            amp_filtrado = std::max(amp_filtrado, std::abs(static_cast<float>(saida_mdspan[i]) - 65.0f));
        }

    std::printf("pixels %ld (%d frames %dx%d)\n", kPixels, kFrames, kAltura, kLargura);
    std::printf("centro_componente_filtrado %.4f\n", static_cast<float>(saida_mdspan[meio]));
    std::printf("ruido_max_bruto %.4f\n", amp_bruto);
    std::printf("ruido_max_filtrado %.4f\n", amp_filtrado);
    std::printf("pixels_manual_vs_mdspan_diferentes %ld\n", diferentes);
    std::printf("ms_manual %.3f\n", t_manual);
    std::printf("ms_mdspan_dinamico %.3f\n", t_mdspan);
    std::printf("ms_mdspan_fixo %.3f\n", t_fixa);
    std::printf("razao_dinamico_manual %.3f\n", t_mdspan / t_manual);
    std::printf("razao_fixo_manual %.3f\n", t_fixa / t_manual);
    std::printf("erro_cuda %s\n", cudaGetErrorString(erro));

    if (erro != cudaSuccess || diferentes != 0 || amp_filtrado >= amp_bruto) {
        std::printf("FALHOU\n");
        return 1;
    }
    std::printf("OK\n");
    return 0;
}
