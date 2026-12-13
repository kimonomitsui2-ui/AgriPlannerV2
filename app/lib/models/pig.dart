import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class Pig {
  final String id;
  final String tag;
  final String name;
  final String breed;
  final String sex;
  final String pigType;
  final String status;
  final String pen;
  final DateTime? birthDate;
  final DateTime? acquisitionDate;
  final double? initialWeight;
  final double? targetWeight;
  final String notes;

  Pig({
    required this.id,
    required this.tag,
    this.name = '',
    this.breed = '',
    this.sex = 'female',
    this.pigType = 'fattening',
    this.status = 'active',
    this.pen = '',
    this.birthDate,
    this.acquisitionDate,
    this.initialWeight,
    this.targetWeight,
    this.notes = '',
  });

  factory Pig.fromRecord(RecordModel r) {
    return Pig(
      id: r.id,
      tag: r.getStringValue('tag'),
      name: r.getStringValue('name'),
      breed: r.getStringValue('breed'),
      sex: r.getStringValue('sex') == 'male' ? 'male' : 'female',
      pigType: r.getStringValue('pigType'),
      status: r.getStringValue('status'),
      pen: r.getStringValue('pen'),
      birthDate: parsePbDate(r.getStringValue('birthDate')),
      acquisitionDate: parsePbDate(r.getStringValue('acquisitionDate')),
      initialWeight: recNum(r, 'initialWeight'),
      targetWeight: recNum(r, 'targetWeight'),
      notes: r.getStringValue('notes'),
    );
  }

  Map<String, dynamic> toBody(String farmId) {
    return {
      'farm': farmId,
      'tag': tag,
      'name': name,
      'breed': breed,
      'sex': sex,
      'pigType': pigType,
      'status': status,
      'pen': pen,
      'birthDate': birthDate == null ? '' : toPbDate(birthDate!),
      'acquisitionDate': acquisitionDate == null
          ? ''
          : toPbDate(acquisitionDate!),
      'initialWeight': initialWeight,
      'targetWeight': targetWeight,
      'notes': notes,
    };
  }

  String get displayName => name.isNotEmpty ? '$name ($tag)' : tag;
}
