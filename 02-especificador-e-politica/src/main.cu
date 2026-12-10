// Capítulo 02: o especificador decide para onde a função é compilada;
// a política decide onde ela roda.
//
// para_celsius() é marcada __host__ __device__: o nvcc a compila duas vezes,
// uma para a CPU e outra para a GPU. O mesmo thrust::transform é chamado
// duas vezes sobre o mesmo frame térmico sintético de 640x512, primeiro com
// thrust::host (roda na CPU) e depois com thrust::device (roda na GPU).
//
// No fim, compara as duas saídas entre si, bit a bit, e com uma referência
// em double.

#include <thrust/execution_policy.h>
#include <thrust/transform.h>
#include <thrust/universal_vector.h>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace {

constexpr int kLargura = 640;
constexpr int kAltura = 512;
constexpr int kPixels = kLargura * kAltura;  // 327.680 pixels, ~1,3 MB em float
constexpr float kGanho = 0.04f;              // kelvin por contagem (didático)
constexpr float kOffset = -273.15f;          // kelvin -> °C
constexpr double kTolerancia = 1e-3;         // °C

std::uint32_t bits_de(float x) {
    std::uint32_t b;
    std::memcpy(&b, &x, sizeof b);
    return b;
}

}  // namespace

// __noinline__ só para a medição: assim a função aparece com nome próprio no
// desassemblado da CPU. Sem ele o compilador a embutiria no laço do Thrust.
__host__ __device__ __noinline__ float para_celsius(float bruto, float ganho, float offset) {
    return bruto * ganho + offset;
}

// Functor com nome: o kernel que o Thrust gera leva "ParaCelsius" no nome,
// o que deixa achar a instrução no SASS.
struct ParaCelsius {
    float ganho;
    float offset;
    __host__ __device__ float operator()(float bruto) const {
        return para_celsius(bruto, ganho, offset);
    }
};

int main() {
    // Frame sintético: fundo de ~20 °C com um gradiente e um ponto quente de
    // 40x40 pixels em ~70 °C. Nada de imagem real de cliente.
    thrust::universal_vector<float> bruto(kPixels);
    for (int y = 0; y < kAltura; ++y) {
        for (int x = 0; x < kLargura; ++x) {
            float contagem = 7330.0f + 0.37f * static_cast<float>(x) + 0.11f * static_cast<float>(y);
            if (x >= 300 && x < 340 && y >= 236 && y < 276) {
                contagem = 8580.0f + 0.5f * static_cast<float>(x - 300);
            }
            bruto[y * kLargura + x] = contagem;
        }
    }

    thrust::universal_vector<float> na_cpu(kPixels);
    thrust::universal_vector<float> na_gpu(kPixels);
    const ParaCelsius op{kGanho, kOffset};

    // Mesma função, mesmo algoritmo, mesmos dados. Só a política muda.
    thrust::transform(thrust::host, bruto.begin(), bruto.end(), na_cpu.begin(), op);
    thrust::transform(thrust::device, bruto.begin(), bruto.end(), na_gpu.begin(), op);

    int diferentes = 0;
    double max_dif_cpu_gpu = 0.0;
    double max_erro_cpu = 0.0;
    double max_erro_gpu = 0.0;
    double soma = 0.0;
    float maxima = -1e30f;
    for (int i = 0; i < kPixels; ++i) {
        const float c = na_cpu[i];
        const float g = na_gpu[i];
        const double ref = static_cast<double>(bruto[i]) * static_cast<double>(kGanho)
                         + static_cast<double>(kOffset);
        if (bits_de(c) != bits_de(g)) ++diferentes;
        max_dif_cpu_gpu = std::fmax(max_dif_cpu_gpu, std::fabs(static_cast<double>(c) - g));
        max_erro_cpu = std::fmax(max_erro_cpu, std::fabs(c - ref));
        max_erro_gpu = std::fmax(max_erro_gpu, std::fabs(g - ref));
        soma += g;
        maxima = std::fmax(maxima, g);
    }

    std::printf("pixels %d\n", kPixels);
    std::printf("media_celsius %.4f\n", soma / kPixels);
    std::printf("maxima_celsius %.4f\n", maxima);
    std::printf("pixels_cpu_gpu_diferentes %d\n", diferentes);
    std::printf("dif_max_cpu_gpu %.3e\n", max_dif_cpu_gpu);
    std::printf("erro_max_cpu_vs_double %.3e\n", max_erro_cpu);
    std::printf("erro_max_gpu_vs_double %.3e\n", max_erro_gpu);

    if (max_erro_cpu > kTolerancia || max_erro_gpu > kTolerancia) {
        std::printf("FALHOU: erro acima de %.0e\n", kTolerancia);
        return 1;
    }
    std::printf("OK\n");
    return 0;
}
