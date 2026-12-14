import 'package:flutter_test/flutter_test.dart';
import 'package:ruta/models/ruta_models.dart';

void main() {
  test('Carona Express aplica até 60% de desconto', () {
    expect(CalculadoraTarifa.percentualCarona(0), 0);
    expect(CalculadoraTarifa.percentualCarona(1), 30);
    expect(CalculadoraTarifa.percentualCarona(2), 45);
    expect(CalculadoraTarifa.percentualCarona(3), 60);
    expect(CalculadoraTarifa.percentualCarona(9), 60);
    expect(CalculadoraTarifa.aplicarDesconto(100, 60), 40);
  });

  test('Valores em reais no padrão brasileiro', () {
    expect(formatarReal(1234.5), 'R\$ 1.234,50');
    expect(formatarReal(9), 'R\$ 9,00');
  });

  test('Agendamento calcula a próxima ocorrência', () {
    final Agendamento agendamento = Agendamento(
      id: '1',
      origem: LugaresSugeridos.saoPaulo[0],
      destino: LugaresSugeridos.saoPaulo[1],
      hora: 7,
      minuto: 30,
      dias: const <int>[1, 2, 3, 4, 5],
      silenciosa: false,
      petFriendly: false,
      caronaExpress: false,
      ativo: true,
      criadoEm: DateTime(2026, 11, 19),
    );
    // 21/11/2026 é sábado: a próxima corrida deve ser segunda, 23/11.
    final DateTime? proxima = agendamento.proximaOcorrencia(DateTime(2026, 11, 21, 10));
    expect(proxima, DateTime(2026, 11, 23, 7, 30));
    expect(agendamento.diasFormatados, 'Seg a Sex');
  });
}
