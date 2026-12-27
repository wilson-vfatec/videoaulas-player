import 'package:flutter_test/flutter_test.dart';
import 'package:fladder/util/nome_aula.dart';

void main() {
  test('nome da aula sem a resolucao do arquivo', () {
    expect(nomeAula('Aula 01- IPI - Operações - 1280x720 1190K'), 'Aula 01- IPI - Operações');
    expect(nomeAula('aula 92 - recursos especial - 640x360 357K'), 'aula 92 - recursos especial');
    expect(nomeAula('Aula 17 - Parte 01 - Recursos'), 'Aula 17 - Parte 01 - Recursos');
    expect(nomeAula('Lei 1280x720 comentada'), 'Lei 1280x720 comentada');
    expect(nomeAula('1280x720'), '1280x720');
    expect(nomeAula('12.01 Controle preventivo de constitucionalidade_⭐⭐'), '12.01 Controle preventivo de constitucionalidade ⭐⭐');
    expect(nomeAula('10.01 Crimes contra a vida_ Homicídio ⭐⭐⭐'), '10.01 Crimes contra a vida: Homicídio ⭐⭐⭐');
    expect(nomeAula('Treino de Questões _  Contrato de Trabalho_ Estrutura'), 'Treino de Questões - Contrato de Trabalho: Estrutura');
    expect(nomeAula('Devido Processo Legal, _Princípio Mãe_ (direitos), Princípio - 640x360 358K'), 'Devido Processo Legal, “Princípio Mãe” (direitos), Princípio');
    expect(nomeAula('Lucro Real (lucro líquido_) - 1280x720 1033K'), 'Lucro Real (lucro líquido)');
    expect(nomeAula('Regime_Tributário'), 'Regime Tributário');
    expect(nomeAula('aula 21 - Dos Procuradores - 640x360 358K_2'), 'aula 21 - Dos Procuradores (2)');
    expect(nomeAula('CGB  Aula 03  Parte 05'), 'CGB Aula 03 Parte 05');
  });
}
