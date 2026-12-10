// Capítulo 01: onde o código roda.
//
// Converte um "frame" térmico sintético e minúsculo (16 pixels) de contagens
// brutas para °C, chamando para_celsius() num laço. Cada resultado é impresso
// e entra numa soma, para o compilador não poder descartar o cálculo.
//
// No fim, compara com uma referência em double. A diferença esperada é de
// alguns milionésimos de grau: float tem ~7 dígitos, e multiplica-depois-soma
// arredonda duas vezes, enquanto a FMA arredonda uma vez só.

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>

#include "radiometria.h"

namespace {

constexpr int kPixels = 16;
constexpr float kGanho = 0.04f;      // kelvin por contagem (didático)
constexpr float kOffset = -273.15f;  // kelvin -> °C
constexpr double kTolerancia = 1e-3; // °C

std::uint32_t bits_de(float x) {
    std::uint32_t b;
    std::memcpy(&b, &x, sizeof b);
    return b;
}

}  // namespace

int main() {
    // Contagens sintéticas: de 7300 (~18,9 °C) a 7900 (~42,9 °C), com um
    // "ponto quente" no pixel 11. Nada de imagem real de cliente.
    float bruto[kPixels];
    for (int i = 0; i < kPixels; ++i) {
        bruto[i] = 7300.0f + 40.0f * static_cast<float>(i);
    }
    bruto[11] = 8100.0f;

    float soma = 0.0f;
    double max_erro = 0.0;
    std::printf("pixel  bruto   celsius\n");
    for (int i = 0; i < kPixels; ++i) {
        const float c = para_celsius(bruto[i], kGanho, kOffset);
        const double ref = static_cast<double>(bruto[i]) * static_cast<double>(kGanho)
                         + static_cast<double>(kOffset);
        max_erro = std::fmax(max_erro, std::fabs(static_cast<double>(c) - ref));
        soma += c;
        std::printf("%5d  %6.0f  %8.4f\n", i, bruto[i], c);
    }

    const float media = soma / static_cast<float>(kPixels);
    std::printf("media_celsius %.4f\n", media);
    std::printf("media_bits 0x%08x\n", bits_de(media));
    std::printf("erro_max_vs_double %.3e\n", max_erro);

    if (max_erro > kTolerancia) {
        std::printf("FALHOU: erro acima de %.0e\n", kTolerancia);
        return 1;
    }
    std::printf("OK\n");
    return 0;
}
