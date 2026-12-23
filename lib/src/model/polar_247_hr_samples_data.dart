import 'package:meta/meta.dart';
import 'package:recase/recase.dart';

/// Automatic sample trigger type for 24/7 HR samples
enum AutomaticSampleTriggerType {
  /// Automatic measurement triggered by user high activity. Contains 1-n samples
  highActivity,

  /// Automatic measurement triggered by user low activity. Contains 1-n samples
  lowActivity,

  /// Automatic measurement triggered by timer. Contains 1 sample
  timed,

  /// Manual measurement (other than exercise) triggered by user. Contains 1-n samples
  manual;

  /// Create an [AutomaticSampleTriggerType] from json
  static AutomaticSampleTriggerType fromJson(String json) =>
      values.byName(json.replaceFirst('TRIGGER_TYPE_', '').camelCase);
}

/// 24/7 heart rate sample group
@immutable
class Polar247HrSample {
  /// Time of day since midnight when this sample group started
  final Duration startTime;

  /// Heart rate samples in BPM
  final List<int> hrSamples;

  /// Trigger type that caused this sample group to be recorded
  final AutomaticSampleTriggerType triggerType;

  /// Constructor
  const Polar247HrSample({
    required this.startTime,
    required this.hrSamples,
    required this.triggerType,
  });

  /// From json
  factory Polar247HrSample.fromJson(Map<String, dynamic> json) =>
      Polar247HrSample(
        startTime: _parseTime(json['startTime'] ?? json['time']),
        hrSamples: (json['hrSamples'] as List).cast<int>(),
        triggerType: AutomaticSampleTriggerType.fromJson(
          json['triggerType'] as String? ?? 'manual',
        ),
      );
}

/// 24/7 heart rate samples data for a single day
@immutable
class Polar247HrSamplesData {
  /// Date of the samples
  final DateTime date;

  /// List of heart rate sample groups for this day
  final List<Polar247HrSample> samples;

  /// Constructor
  const Polar247HrSamplesData({required this.date, required this.samples});

  /// From json
  factory Polar247HrSamplesData.fromJson(Map<String, dynamic> json) =>
      Polar247HrSamplesData(
        date: _parseDate(json['date']),
        samples: (json['samples'] as List)
            .map((e) => Polar247HrSample.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

DateTime _parseDate(dynamic json) => switch (json) {
  String() => DateTime.parse(json),
  Map() => DateTime(
    json['year'] as int,
    json['month'] as int,
    json['day'] as int,
  ),
  _ => throw FormatException('Invalid date: $json'),
};

Duration _parseTime(dynamic json) => switch (json) {
  int() => Duration(milliseconds: json),
  Map() => Duration(
    hours: (json['hour'] as int?) ?? 0,
    minutes: (json['minute'] as int?) ?? 0,
    seconds: (json['second'] as int?) ?? 0,
    microseconds: ((json['nanosecond'] as int?) ?? 0) ~/ 1000,
  ),
  _ => throw FormatException('Invalid time: $json'),
};
