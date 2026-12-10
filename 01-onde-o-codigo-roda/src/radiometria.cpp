// Conversão radiométrica: contagem bruta do sensor térmico -> °C.
//
// A função fica sozinha neste arquivo, sem nenhum #include, por dois motivos:
//  1. o compilador não pode embuti-la no laço de main.cpp (outra unidade de
//     tradução, sem LTO), então a instrução de multiplica-e-soma aparece com
//     nome próprio no desassemblado;
//  2. sem cabeçalhos, ela compila para AArch64 (CPU da Jetson) nesta máquina
//     x86, sem precisar de sysroot ARM.
//
// Modelo didático: a curva radiométrica real de uma câmera não é
// necessariamente linear.
float para_celsius(float bruto, float ganho, float offset) {
    return bruto * ganho + offset;
}
