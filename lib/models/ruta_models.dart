import 'dart:math' as math;

// ---------------------------------------------------------------------------
// Formatadores (padrão brasileiro)
// ---------------------------------------------------------------------------

/// Formata um valor em reais (ex.: R$ 1.234,50).
String formatarReal(double valor) {
  final bool negativo = valor < 0;
  final List<String> partes = valor.abs().toStringAsFixed(2).split('.');
  final String inteiro = partes[0];
  final StringBuffer buffer = StringBuffer();
  for (int i = 0; i < inteiro.length; i++) {
    final int posicaoDoFim = inteiro.length - i;
    buffer.write(inteiro[i]);
    if (posicaoDoFim > 1 && posicaoDoFim % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${negativo ? '-' : ''}R\$ ${buffer.toString()},${partes[1]}';
}

/// Formata distância em quilômetros (ex.: 4,2 km).
String formatarDistancia(double km) {
  return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// Formata duração em minutos (ex.: 18 min, 1 h 05 min).
String formatarDuracao(double minutos) {
  final int total = math.max(1, minutos.round());
  if (total < 60) {
    return '$total min';
  }
  final int horas = total ~/ 60;
  final int resto = total % 60;
  return resto == 0 ? '$horas h' : '$horas h ${doisDigitos(resto)} min';
}

String doisDigitos(int valor) => valor.toString().padLeft(2, '0');

/// Formata data e hora (ex.: 19/11 às 07:30).
String formatarDataHora(DateTime data) {
  return '${doisDigitos(data.day)}/${doisDigitos(data.month)} às ${doisDigitos(data.hour)}:${doisDigitos(data.minute)}';
}

// ---------------------------------------------------------------------------
// Lugar
// ---------------------------------------------------------------------------

class Lugar {
  const Lugar({required this.nome, required this.lat, required this.lng});

  final String nome;
  final double lat;
  final double lng;

  /// Nome sem o complemento após o travessão (ex.: "Largo da Batata").
  String get nomeCurto {
    final int indice = nome.indexOf(' – ');
    return indice > 0 ? nome.substring(0, indice) : nome;
  }

  bool mesmoLocal(Lugar outro) {
    return (lat - outro.lat).abs() < 0.0001 && (lng - outro.lng).abs() < 0.0001;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'nome': nome,
        'lat': lat,
        'lng': lng,
      };

  factory Lugar.fromJson(Map<String, dynamic> json) {
    return Lugar(
      nome: json['nome'] as String? ?? 'Local',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }
}

/// Lugares sugeridos em São Paulo para escolha rápida.
class LugaresSugeridos {
  LugaresSugeridos._();

  static const Lugar origemPadrao = Lugar(
    nome: 'Av. Paulista, 1578 – Bela Vista',
    lat: -23.561414,
    lng: -46.655881,
  );

  static const List<Lugar> saoPaulo = <Lugar>[
    origemPadrao,
    Lugar(nome: 'Parque Ibirapuera – Portão 3', lat: -23.587416, lng: -46.657634),
    Lugar(nome: 'Aeroporto de Congonhas – Campo Belo', lat: -23.626110, lng: -46.656387),
    Lugar(nome: 'Estação da Luz – Centro', lat: -23.534540, lng: -46.635290),
    Lugar(nome: 'Largo da Batata – Pinheiros', lat: -23.567200, lng: -46.693700),
    Lugar(nome: 'USP – Cidade Universitária', lat: -23.559500, lng: -46.731300),
    Lugar(nome: 'Mercado Municipal – Centro', lat: -23.541700, lng: -46.629700),
    Lugar(nome: 'Allianz Parque – Perdizes', lat: -23.527500, lng: -46.678300),
  ];
}

// ---------------------------------------------------------------------------
// Motorista
// ---------------------------------------------------------------------------

class Motorista {
  const Motorista({
    required this.id,
    required this.nome,
    required this.carro,
    required this.placa,
    required this.nota,
    required this.totalCorridas,
    required this.aceitaPet,
    required this.deslocamentoLat,
    required this.deslocamentoLng,
    required this.minutosAteVoce,
  });

  final String id;
  final String nome;
  final String carro;
  final String placa;
  final double nota;
  final int totalCorridas;
  final bool aceitaPet;

  /// Posição relativa à origem do passageiro (simula motoristas próximos).
  final double deslocamentoLat;
  final double deslocamentoLng;
  final int minutosAteVoce;

  String get iniciais {
    final List<String> partes = nome.trim().split(RegExp(r'\s+'));
    if (partes.length == 1) {
      return partes.first.substring(0, 1).toUpperCase();
    }
    return '${partes.first.substring(0, 1)}${partes.last.substring(0, 1)}'.toUpperCase();
  }

  String get primeiroNome => nome.split(' ').first;

  String get notaFormatada => nota.toStringAsFixed(2).replaceAll('.', ',');

  static const List<Motorista> catalogo = <Motorista>[
    Motorista(
      id: 'mot_01',
      nome: 'Juliana Santos',
      carro: 'HB20S branco',
      placa: 'GHK-7C02',
      nota: 4.99,
      totalCorridas: 2410,
      aceitaPet: true,
      deslocamentoLat: -0.0032,
      deslocamentoLng: 0.0049,
      minutosAteVoce: 3,
    ),
    Motorista(
      id: 'mot_02',
      nome: 'Marcos Oliveira',
      carro: 'Onix Plus prata',
      placa: 'FXT-2B41',
      nota: 4.97,
      totalCorridas: 1820,
      aceitaPet: true,
      deslocamentoLat: 0.0041,
      deslocamentoLng: 0.0030,
      minutosAteVoce: 4,
    ),
    Motorista(
      id: 'mot_03',
      nome: 'Ricardo Almeida',
      carro: 'Corolla preto',
      placa: 'RTA-9D55',
      nota: 4.92,
      totalCorridas: 980,
      aceitaPet: false,
      deslocamentoLat: 0.0058,
      deslocamentoLng: -0.0042,
      minutosAteVoce: 5,
    ),
    Motorista(
      id: 'mot_04',
      nome: 'Fernanda Lima',
      carro: 'Kwid vermelho',
      placa: 'BRA-3E17',
      nota: 4.95,
      totalCorridas: 640,
      aceitaPet: true,
      deslocamentoLat: -0.0050,
      deslocamentoLng: -0.0031,
      minutosAteVoce: 6,
    ),
    Motorista(
      id: 'mot_05',
      nome: 'Paulo Henrique',
      carro: 'Spin cinza (7 lugares)',
      placa: 'QWE-1F88',
      nota: 4.89,
      totalCorridas: 3120,
      aceitaPet: true,
      deslocamentoLat: 0.0021,
      deslocamentoLng: -0.0070,
      minutosAteVoce: 4,
    ),
    Motorista(
      id: 'mot_06',
      nome: 'Camila Rocha',
      carro: 'Yaris azul',
      placa: 'JKL-5G23',
      nota: 4.98,
      totalCorridas: 1475,
      aceitaPet: false,
      deslocamentoLat: -0.0071,
      deslocamentoLng: 0.0012,
      minutosAteVoce: 7,
    ),
  ];

  static Motorista? buscarPorId(String? id) {
    if (id == null) {
      return null;
    }
    for (final Motorista motorista in catalogo) {
      if (motorista.id == id) {
        return motorista;
      }
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Preferências de corrida
// ---------------------------------------------------------------------------

class PreferenciasCorrida {
  const PreferenciasCorrida({this.silenciosa = false, this.petFriendly = false});

  final bool silenciosa;
  final bool petFriendly;

  PreferenciasCorrida copyWith({bool? silenciosa, bool? petFriendly}) {
    return PreferenciasCorrida(
      silenciosa: silenciosa ?? this.silenciosa,
      petFriendly: petFriendly ?? this.petFriendly,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'silenciosa': silenciosa,
        'petFriendly': petFriendly,
      };

  factory PreferenciasCorrida.fromJson(Map<String, dynamic> json) {
    return PreferenciasCorrida(
      silenciosa: json['silenciosa'] as bool? ?? false,
      petFriendly: json['petFriendly'] as bool? ?? false,
    );
  }
}

// ---------------------------------------------------------------------------
// Tarifa (preço fechado e transparente)
// ---------------------------------------------------------------------------

class CalculadoraTarifa {
  CalculadoraTarifa._();

  static const double bandeirada = 5.00;
  static const double valorPorKm = 2.10;
  static const double valorPorMinuto = 0.35;
  static const double tarifaMinima = 9.00;
  static const double adicionalPet = 2.50;
  static const int descontoMaximoCarona = 60;

  /// Valor cheio da corrida, antes de qualquer desconto.
  static double valorBase({
    required double distanciaKm,
    required double duracaoMin,
    required bool petFriendly,
  }) {
    final double bruto = bandeirada +
        (distanciaKm * valorPorKm) +
        (duracaoMin * valorPorMinuto) +
        (petFriendly ? adicionalPet : 0);
    return double.parse(math.max(bruto, tarifaMinima).toStringAsFixed(2));
  }

  /// Desconto da Carona Express conforme quantas pessoas dividem o trajeto.
  /// 1 pessoa = 30%, 2 pessoas = 45%, 3 pessoas = 60% (máximo).
  static int percentualCarona(int pessoasDividindo) {
    if (pessoasDividindo <= 0) {
      return 0;
    }
    if (pessoasDividindo == 1) {
      return 30;
    }
    if (pessoasDividindo == 2) {
      return 45;
    }
    return descontoMaximoCarona;
  }

  static double aplicarDesconto(double valor, int percentual) {
    final int percentualSeguro = percentual.clamp(0, descontoMaximoCarona).toInt();
    return double.parse((valor * (100 - percentualSeguro) / 100).toStringAsFixed(2));
  }
}

// ---------------------------------------------------------------------------
// Corrida (histórico do passageiro)
// ---------------------------------------------------------------------------

class Corrida {
  const Corrida({
    required this.id,
    required this.origem,
    required this.destino,
    required this.distanciaKm,
    required this.duracaoMin,
    required this.valorBase,
    required this.percentualDesconto,
    required this.valorFinal,
    required this.caronaExpress,
    required this.pessoasDividindo,
    required this.silenciosa,
    required this.petFriendly,
    required this.motoristaNome,
    required this.motoristaCarro,
    required this.dataHora,
    required this.status,
  });

  final String id;
  final Lugar origem;
  final Lugar destino;
  final double distanciaKm;
  final double duracaoMin;
  final double valorBase;
  final int percentualDesconto;
  final double valorFinal;
  final bool caronaExpress;
  final int pessoasDividindo;
  final bool silenciosa;
  final bool petFriendly;
  final String motoristaNome;
  final String motoristaCarro;
  final DateTime dataHora;

  /// 'concluida' ou 'cancelada'.
  final String status;

  bool get concluida => status == 'concluida';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'origem': origem.toJson(),
        'destino': destino.toJson(),
        'distanciaKm': distanciaKm,
        'duracaoMin': duracaoMin,
        'valorBase': valorBase,
        'percentualDesconto': percentualDesconto,
        'valorFinal': valorFinal,
        'caronaExpress': caronaExpress,
        'pessoasDividindo': pessoasDividindo,
        'silenciosa': silenciosa,
        'petFriendly': petFriendly,
        'motoristaNome': motoristaNome,
        'motoristaCarro': motoristaCarro,
        'dataHora': dataHora.toIso8601String(),
        'status': status,
      };

  factory Corrida.fromJson(Map<String, dynamic> json) {
    return Corrida(
      id: json['id'] as String,
      origem: Lugar.fromJson(Map<String, dynamic>.from(json['origem'] as Map)),
      destino: Lugar.fromJson(Map<String, dynamic>.from(json['destino'] as Map)),
      distanciaKm: (json['distanciaKm'] as num).toDouble(),
      duracaoMin: (json['duracaoMin'] as num).toDouble(),
      valorBase: (json['valorBase'] as num).toDouble(),
      percentualDesconto: (json['percentualDesconto'] as num).toInt(),
      valorFinal: (json['valorFinal'] as num).toDouble(),
      caronaExpress: json['caronaExpress'] as bool? ?? false,
      pessoasDividindo: (json['pessoasDividindo'] as num?)?.toInt() ?? 0,
      silenciosa: json['silenciosa'] as bool? ?? false,
      petFriendly: json['petFriendly'] as bool? ?? false,
      motoristaNome: json['motoristaNome'] as String? ?? '',
      motoristaCarro: json['motoristaCarro'] as String? ?? '',
      dataHora: DateTime.parse(json['dataHora'] as String),
      status: json['status'] as String? ?? 'concluida',
    );
  }
}

// ---------------------------------------------------------------------------
// Agendamento recorrente
// ---------------------------------------------------------------------------

class Agendamento {
  const Agendamento({
    required this.id,
    required this.origem,
    required this.destino,
    required this.hora,
    required this.minuto,
    required this.dias,
    required this.silenciosa,
    required this.petFriendly,
    required this.caronaExpress,
    required this.ativo,
    required this.criadoEm,
  });

  final String id;
  final Lugar origem;
  final Lugar destino;
  final int hora;
  final int minuto;

  /// Dias da semana no padrão DateTime.weekday: 1 = Seg ... 7 = Dom.
  final List<int> dias;
  final bool silenciosa;
  final bool petFriendly;
  final bool caronaExpress;
  final bool ativo;
  final DateTime criadoEm;

  static const List<String> nomesDias = <String>['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  String get horarioFormatado => '${doisDigitos(hora)}:${doisDigitos(minuto)}';

  String get diasFormatados {
    final List<int> ordenados = List<int>.from(dias)..sort();
    if (ordenados.length == 7) {
      return 'Todos os dias';
    }
    if (ordenados.length == 5 && ordenados.first == 1 && ordenados.last == 5) {
      return 'Seg a Sex';
    }
    if (ordenados.length == 2 && ordenados.first == 6 && ordenados.last == 7) {
      return 'Fins de semana';
    }
    return ordenados.map((int dia) => nomesDias[dia - 1]).join(', ');
  }

  /// Próxima data em que este agendamento acontece, a partir de [agora].
  DateTime? proximaOcorrencia(DateTime agora) {
    if (dias.isEmpty) {
      return null;
    }
    for (int deslocamento = 0; deslocamento <= 7; deslocamento++) {
      final DateTime dia = DateTime(agora.year, agora.month, agora.day + deslocamento, hora, minuto);
      if (dias.contains(dia.weekday) && dia.isAfter(agora)) {
        return dia;
      }
    }
    return null;
  }

  Agendamento copyWith({bool? ativo}) {
    return Agendamento(
      id: id,
      origem: origem,
      destino: destino,
      hora: hora,
      minuto: minuto,
      dias: dias,
      silenciosa: silenciosa,
      petFriendly: petFriendly,
      caronaExpress: caronaExpress,
      ativo: ativo ?? this.ativo,
      criadoEm: criadoEm,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'origem': origem.toJson(),
        'destino': destino.toJson(),
        'hora': hora,
        'minuto': minuto,
        'dias': dias,
        'silenciosa': silenciosa,
        'petFriendly': petFriendly,
        'caronaExpress': caronaExpress,
        'ativo': ativo,
        'criadoEm': criadoEm.toIso8601String(),
      };

  factory Agendamento.fromJson(Map<String, dynamic> json) {
    return Agendamento(
      id: json['id'] as String,
      origem: Lugar.fromJson(Map<String, dynamic>.from(json['origem'] as Map)),
      destino: Lugar.fromJson(Map<String, dynamic>.from(json['destino'] as Map)),
      hora: (json['hora'] as num).toInt(),
      minuto: (json['minuto'] as num).toInt(),
      dias: (json['dias'] as List<dynamic>).map((dynamic dia) => (dia as num).toInt()).toList(),
      silenciosa: json['silenciosa'] as bool? ?? false,
      petFriendly: json['petFriendly'] as bool? ?? false,
      caronaExpress: json['caronaExpress'] as bool? ?? false,
      ativo: json['ativo'] as bool? ?? true,
      criadoEm: DateTime.parse(json['criadoEm'] as String),
    );
  }
}

// ---------------------------------------------------------------------------
// Modo Motorista
// ---------------------------------------------------------------------------

/// Plano de taxa fixa do motorista. Nenhuma comissão é cobrada por corrida.
enum PlanoMotorista {
  diario('Diário', 19.90, 'por dia em que você ficar online'),
  mensal('Mensal', 349.00, 'por mês, corridas ilimitadas');

  const PlanoMotorista(this.rotulo, this.valor, this.descricao);

  final String rotulo;
  final double valor;
  final String descricao;

  /// Custo equivalente por dia (o mensal é dividido por 30).
  double get custoPorDia => this == PlanoMotorista.diario ? valor : valor / 30;

  static PlanoMotorista porNome(String? nome) {
    for (final PlanoMotorista plano in PlanoMotorista.values) {
      if (plano.name == nome) {
        return plano;
      }
    }
    return PlanoMotorista.diario;
  }
}

/// Corrida vista pelo motorista (solicitação simulada ou corrida concluída).
class CorridaMotorista {
  const CorridaMotorista({
    required this.id,
    required this.passageiro,
    required this.origem,
    required this.destino,
    required this.distanciaKm,
    required this.duracaoMin,
    required this.valor,
    required this.silenciosa,
    required this.petFriendly,
    required this.caronaExpress,
    required this.pessoasDividindo,
    required this.dataHora,
  });

  final String id;
  final String passageiro;
  final Lugar origem;
  final Lugar destino;
  final double distanciaKm;
  final double duracaoMin;

  /// Valor total que o motorista recebe (100%, sem comissão).
  final double valor;
  final bool silenciosa;
  final bool petFriendly;
  final bool caronaExpress;
  final int pessoasDividindo;
  final DateTime dataHora;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'passageiro': passageiro,
        'origem': origem.toJson(),
        'destino': destino.toJson(),
        'distanciaKm': distanciaKm,
        'duracaoMin': duracaoMin,
        'valor': valor,
        'silenciosa': silenciosa,
        'petFriendly': petFriendly,
        'caronaExpress': caronaExpress,
        'pessoasDividindo': pessoasDividindo,
        'dataHora': dataHora.toIso8601String(),
      };

  factory CorridaMotorista.fromJson(Map<String, dynamic> json) {
    return CorridaMotorista(
      id: json['id'] as String,
      passageiro: json['passageiro'] as String? ?? 'Passageiro',
      origem: Lugar.fromJson(Map<String, dynamic>.from(json['origem'] as Map)),
      destino: Lugar.fromJson(Map<String, dynamic>.from(json['destino'] as Map)),
      distanciaKm: (json['distanciaKm'] as num).toDouble(),
      duracaoMin: (json['duracaoMin'] as num).toDouble(),
      valor: (json['valor'] as num).toDouble(),
      silenciosa: json['silenciosa'] as bool? ?? false,
      petFriendly: json['petFriendly'] as bool? ?? false,
      caronaExpress: json['caronaExpress'] as bool? ?? false,
      pessoasDividindo: (json['pessoasDividindo'] as num?)?.toInt() ?? 0,
      dataHora: DateTime.parse(json['dataHora'] as String),
    );
  }
}
