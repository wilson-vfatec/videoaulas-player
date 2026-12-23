import 'package:flutter_test/flutter_test.dart';
import 'package:fladder/util/nome_aula.dart';

void main() {
  test('nome da aula sem a resolucao do arquivo', () {
    expect(nomeAula('Aula 01- IPI - Operações - 1280x720 1190K'), 'Aula 01- IPI - Operações');
    expect(nomeAula('aula 92 - recursos especial - 640x360 357K'), 'aula 92 - recursos especial');
    expect(nomeAula('Aula 17 - Parte 01 - Recursos'), 'Aula 17 - Parte 01 - Recursos');
    expect(nomeAula('Lei 1280x720 comentada'), 'Lei 1280x720 comentada');
    expect(nomeAula('1280x720'), '1280x720');
  });
}
