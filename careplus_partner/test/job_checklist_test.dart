import 'package:care_plus_partner/data/api/booking_dto.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json(List<int> done) => {
      'id': 'RC-9',
      'category': 'RasoiSpark',
      'service': 'Hob · Cleaning',
      'status': 'In Progress',
      'customer_name': 'Test',
      'total_amount': 924,
      'area': 'Home',
      'created_at': '2026-12-08T10:00:00Z',
      'workNotes': 'Burners clogged',
      'checklist': ['a', 'b', 'c', 'd', 'e'],
      'checklistDone': done,
    };

void main() {
  test('checklist is parsed and complete only when every item is ticked', () {
    final partial = BookingDto.fromJson(_json([0, 1, 2]));
    expect(partial.workNotes, 'Burners clogged');
    expect(partial.checklist.length, 5);
    expect(partial.checklistComplete, isFalse);
    expect(BookingDto.fromJson(_json([0, 1, 2, 3, 4])).checklistComplete, isTrue);
    expect(partial.copyWith(checklistDone: [0, 1, 2, 3, 4]).checklistComplete, isTrue);
  });

  test('older bookings without a checklist are not blocked', () {
    final j = _json([])..remove('checklist');
    expect(BookingDto.fromJson(j).checklistComplete, isTrue);
  });
}
