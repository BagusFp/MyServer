import 'dart:convert';

/// Tingkat risiko sebuah langkah atau playbook.
enum PlaybookRisk { safe, warn, danger }

/// Jenis langkah yang didukung runner.
enum PlaybookStepKind { command, service, wait, check, approval }

/// Satu langkah di dalam playbook.
class PlaybookStep {
  final String id;
  final PlaybookStepKind kind;
  final String label;

  /// Perintah shell untuk [PlaybookStepKind.command] dan
  /// [PlaybookStepKind.check]. Boleh memakai placeholder `{{variabel}}`.
  final String command;

  /// Unit systemd untuk [PlaybookStepKind.service].
  final String unit;

  /// Aksi systemd: start, stop, restart, reload.
  final String action;

  /// Durasi untuk [PlaybookStepKind.wait].
  final int seconds;

  /// Jalankan lewat sudo (password dari sesi SSH, bukan argv).
  final bool sudo;

  final PlaybookRisk risk;

  const PlaybookStep({
    required this.id,
    required this.kind,
    required this.label,
    this.command = '',
    this.unit = '',
    this.action = 'restart',
    this.seconds = 2,
    this.sudo = false,
    this.risk = PlaybookRisk.safe,
  });

  PlaybookStep copyWith({
    String? id,
    PlaybookStepKind? kind,
    String? label,
    String? command,
    String? unit,
    String? action,
    int? seconds,
    bool? sudo,
    PlaybookRisk? risk,
  }) {
    return PlaybookStep(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      label: label ?? this.label,
      command: command ?? this.command,
      unit: unit ?? this.unit,
      action: action ?? this.action,
      seconds: seconds ?? this.seconds,
      sudo: sudo ?? this.sudo,
      risk: risk ?? this.risk,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'label': label,
    'command': command,
    'unit': unit,
    'action': action,
    'seconds': seconds,
    'sudo': sudo,
    'risk': risk.name,
  };

  factory PlaybookStep.fromJson(Map<String, dynamic> json) {
    PlaybookStepKind kind = PlaybookStepKind.command;
    for (final candidate in PlaybookStepKind.values) {
      if (candidate.name == json['kind']) {
        kind = candidate;
        break;
      }
    }
    PlaybookRisk risk = PlaybookRisk.safe;
    for (final candidate in PlaybookRisk.values) {
      if (candidate.name == json['risk']) {
        risk = candidate;
        break;
      }
    }
    return PlaybookStep(
      id: json['id'] as String? ?? 'step',
      kind: kind,
      label: json['label'] as String? ?? 'Langkah',
      command: json['command'] as String? ?? '',
      unit: json['unit'] as String? ?? '',
      action: json['action'] as String? ?? 'restart',
      seconds: (json['seconds'] as num?)?.toInt() ?? 2,
      sudo: json['sudo'] as bool? ?? false,
      risk: risk,
    );
  }
}

/// Playbook adalah urutan langkah yang bisa dijalankan sekali ketuk.
class Playbook {
  final String id;
  final String name;
  final String description;
  final String iconKey;

  /// Nama variabel yang diminta saat playbook dijalankan.
  final List<String> variables;
  final List<PlaybookStep> steps;

  /// Template bawaan tidak disimpan di perangkat dan tidak bisa dihapus.
  final bool builtIn;

  /// Berhenti di langkah pertama yang gagal.
  final bool stopOnFailure;

  const Playbook({
    required this.id,
    required this.name,
    required this.description,
    this.iconKey = 'bolt',
    this.variables = const [],
    required this.steps,
    this.builtIn = false,
    this.stopOnFailure = true,
  });

  PlaybookRisk get risk {
    var result = PlaybookRisk.safe;
    for (final step in steps) {
      if (step.risk.index > result.index) result = step.risk;
    }
    return result;
  }

  Playbook copyWith({
    String? id,
    String? name,
    String? description,
    String? iconKey,
    List<String>? variables,
    List<PlaybookStep>? steps,
    bool? builtIn,
    bool? stopOnFailure,
  }) {
    return Playbook(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      iconKey: iconKey ?? this.iconKey,
      variables: variables ?? this.variables,
      steps: steps ?? this.steps,
      builtIn: builtIn ?? this.builtIn,
      stopOnFailure: stopOnFailure ?? this.stopOnFailure,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'iconKey': iconKey,
    'variables': variables,
    'steps': steps.map((step) => step.toJson()).toList(),
    'stopOnFailure': stopOnFailure,
  };

  factory Playbook.fromJson(Map<String, dynamic> json) => Playbook(
    id: json['id'] as String? ?? 'playbook',
    name: json['name'] as String? ?? 'Playbook',
    description: json['description'] as String? ?? '',
    iconKey: json['iconKey'] as String? ?? 'bolt',
    variables:
        (json['variables'] as List<dynamic>?)?.map((e) => '$e').toList() ??
        const [],
    steps:
        (json['steps'] as List<dynamic>?)
            ?.map((e) => PlaybookStep.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [],
    stopOnFailure: json['stopOnFailure'] as bool? ?? true,
  );

  String encode() => jsonEncode(toJson());
}
