import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/data/playbook_models.dart';
import 'package:serversaku/services/playbook_service.dart';

void main() {
  group('Playbook templates', () {
    test('semua template punya id unik dan langkah', () {
      final ids = <String>{};
      for (final playbook in PlaybookTemplates.all) {
        expect(ids.add(playbook.id), isTrue, reason: playbook.id);
        expect(playbook.steps, isNotEmpty, reason: playbook.name);
        expect(playbook.name.trim(), isNotEmpty);
        expect(playbook.description.trim(), isNotEmpty);
      }
    });

    test('template Laravel memakai variabel path dan branch', () {
      final template = PlaybookTemplates.deployLaravel;
      expect(template.variables, containsAll(['path', 'branch']));
      final allCommands = template.steps
          .map((step) => '${step.command} ${step.unit}')
          .join(' ');
      expect(allCommands, contains('{{path}}'));
      expect(allCommands, contains('{{branch}}'));
    });

    test('template berisiko punya langkah danger', () {
      expect(PlaybookTemplates.deployLaravel.risk, PlaybookRisk.danger);
      expect(PlaybookTemplates.healthCheck.risk, PlaybookRisk.safe);
    });
  });

  group('Substitusi variabel', () {
    test('nilai dengan spasi di-quote', () {
      final result = substitutePlaybookVariables('cd {{path}} && ls', {
        'path': '/var/www/my app',
      });
      expect(result, "cd '/var/www/my app' && ls");
    });

    test('nilai aman tidak diberi quote tambahan', () {
      final result = substitutePlaybookVariables('cd {{path}}', {
        'path': '/var/www/app',
      });
      expect(result, 'cd /var/www/app');
    });

    test('variabel kosong dibiarkan agar terdeteksi', () {
      final result = substitutePlaybookVariables('cd {{path}}', {'path': '  '});
      expect(result, 'cd {{path}}');
    });

    test('missingPlaybookVariables menemukan yang belum diisi', () {
      final missing = missingPlaybookVariables(
        PlaybookTemplates.deployLaravel,
        {'path': '/var/www/app'},
      );
      expect(missing, ['branch']);
    });
  });

  group('Serialisasi Playbook', () {
    test('round-trip mempertahankan langkah, risiko, dan variabel', () {
      final playbook = Playbook(
        id: 'custom-1',
        name: 'Uji',
        description: 'Deskripsi',
        variables: const ['path'],
        stopOnFailure: false,
        steps: const [
          PlaybookStep(
            id: 's1',
            kind: PlaybookStepKind.check,
            label: 'Cek folder',
            command: 'test -d {{path}}',
            risk: PlaybookRisk.warn,
            sudo: true,
          ),
          PlaybookStep(
            id: 's2',
            kind: PlaybookStepKind.wait,
            label: 'Tunggu',
            seconds: 3,
          ),
        ],
      );
      final decoded = Playbook.fromJson(playbook.toJson());
      expect(decoded.id, playbook.id);
      expect(decoded.name, playbook.name);
      expect(decoded.variables, playbook.variables);
      expect(decoded.stopOnFailure, isFalse);
      expect(decoded.steps, hasLength(2));
      expect(decoded.steps.first.kind, PlaybookStepKind.check);
      expect(decoded.steps.first.sudo, isTrue);
      expect(decoded.steps.first.risk, PlaybookRisk.warn);
      expect(decoded.steps.last.seconds, 3);
    });

    test('risiko playbook mengikuti langkah paling berat', () {
      final playbook = Playbook(
        id: 'x',
        name: 'X',
        description: '',
        steps: const [
          PlaybookStep(
            id: 'safe',
            kind: PlaybookStepKind.command,
            label: 'Aman',
            command: 'true',
          ),
          PlaybookStep(
            id: 'danger',
            kind: PlaybookStepKind.command,
            label: 'Hapus',
            command: 'rm -rf /tmp/x',
            risk: PlaybookRisk.danger,
          ),
        ],
      );
      expect(playbook.risk, PlaybookRisk.danger);
    });

    test('PlaybookRunner.parseExitOutput membaca exit code bukan timestamp', () {
      const marker = '__SAKU_EXIT_1734329345123456__:';
      final ok = PlaybookRunner.parseExitOutput(
        '06:15:01 up 12 min\n${marker}0',
        marker,
      );
      expect(ok.code, 0);
      expect(ok.output, '06:15:01 up 12 min');

      final fail = PlaybookRunner.parseExitOutput(
        'nginx: configuration file test failed\n${marker}1',
        marker,
      );
      expect(fail.code, 1);
      expect(fail.output, 'nginx: configuration file test failed');
    });

    test('webReload menjalankan nginx -t dengan sudo', () {
      expect(PlaybookTemplates.webReload.steps.first.command, 'nginx -t');
      expect(PlaybookTemplates.webReload.steps.first.sudo, isTrue);
    });
  });
}
