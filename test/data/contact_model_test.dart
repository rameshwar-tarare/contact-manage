import 'package:contactmanager/data/models/contact_model.dart';
import 'package:contactmanager/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContactModel serialization', () {
    test('parses complete DummyJSON user payload', () {
      final json = {
        'id': 1,
        'firstName': 'Emily',
        'lastName': 'Johnson',
        'email': 'emily.johnson@x.dummyjson.com',
        'phone': '+81 965-431-3024',
        'image': 'https://dummyjson.com/icon/emilys/128',
        'username': 'emilys',
        'age': 28,
        'gender': 'female',
        'birthDate': '1996-5-30',
        'university': 'University of Wisconsin--Madison',
        'company': {
          'name': 'Dooley, Kozey and Cronin',
          'title': 'Sales Manager',
          'department': 'Engineering',
        },
        'address': {
          'address': '626 Main Street',
          'city': 'Phoenix',
          'state': 'Mississippi',
          'postalCode': '29112',
          'country': 'United States',
        },
      };

      final now = DateTime.utc(2026, 1, 1);
      final model = ContactModel.fromJson(json, updatedAt: now);

      expect(model.id, 1);
      expect(model.remoteId, 1);
      expect(model.firstName, 'Emily');
      expect(model.lastName, 'Johnson');
      expect(model.companyName, 'Dooley, Kozey and Cronin');
      expect(model.city, 'Phoenix');
      expect(model.syncStatus, SyncStatus.synced);

      final roundTripDb = ContactModel.fromDbMap(model.toDbMap());
      expect(roundTripDb, model);

      final entity = model.toEntity();
      expect(entity.fullName, 'Emily Johnson');
      expect(ContactModel.fromEntity(entity), model);
    });

    test('handles missing and null fields gracefully', () {
      final model = ContactModel.fromJson({'id': '42'});

      expect(model.id, 42);
      expect(model.firstName, '');
      expect(model.lastName, '');
      expect(model.email, '');
      expect(model.phone, '');
      expect(model.companyName, '');
      expect(model.city, '');
      expect(model.toEntity().fullName, 'Unnamed Contact');
      expect(model.toEntity().displayEmail, 'No email');
      expect(model.toEntity().displayPhone, 'No phone');
    });

    test('toJson omits empty optional nested objects', () {
      final model = ContactModel(
        id: -1,
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@example.com',
        phone: '+44 1234 567890',
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final json = model.toJson();
      expect(json['firstName'], 'Ada');
      expect(json.containsKey('company'), isFalse);
      expect(json.containsKey('address'), isFalse);
    });

    test('RemoteUsersPage calculates hasMore accurately', () {
      final page1 = RemoteUsersPage.fromJson({
        'users': [
          {'id': 1, 'firstName': 'A'},
          {'id': 2, 'firstName': 'B'},
        ],
        'total': 5,
        'skip': 0,
        'limit': 2,
      });
      expect(page1.hasMore, isTrue);

      final finalPage = RemoteUsersPage.fromJson({
        'users': [
          {'id': 5, 'firstName': 'E'},
        ],
        'total': 5,
        'skip': 4,
        'limit': 2,
      });
      expect(finalPage.hasMore, isFalse);
    });
  });
}
