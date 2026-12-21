import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/explore/services/location_search_service.dart';
import 'package:frontend/features/profile/screens/farm_location_page.dart';
import 'package:frontend/shared/data/farm_service.dart';
import 'package:latlong2/latlong.dart';

import 'support/fake_api.dart';

// The Farm Location screen: adding a farm, moving one, and the pin it needs.

Map<String, dynamic> _farm({String status = 'verified', bool pin = true}) => {
      'address_id': 40,
      'region': 'REGION III',
      'province': 'BULACAN',
      'city_municipality': 'CITY OF MALOLOS',
      'barangay': 'Bulihan',
      'zip_code': '3000',
      'street_details': 'Purok 4',
      'landmark': null,
      'latitude': pin ? 14.8613 : null,
      'longitude': pin ? 120.8092 : null,
      'verification_status': status,
    };

Map<String, dynamic> _sent(FakeApi api) =>
    jsonDecode(api.requests.lastWhere((r) => r.method == 'PUT').body) as Map<String, dynamic>;

/// Answers a save the way the server does (sameFarmAddress): the same farm,
/// field by field with text trimmed and empty counting as none, keeps
/// [saved]'s status; anything else is a moved farm, back to pending.
FakeRoute _serverSave(Map<String, dynamic> saved) => (request) {
      final sent = jsonDecode(request.body) as Map<String, dynamic>;
      String text(Object? value) => value is String ? value.trim() : '';
      const texts = ['region', 'province', 'city_municipality', 'barangay', 'zip_code', 'street_details', 'landmark'];
      final same = texts.every((key) => text(saved[key]) == text(sent[key])) &&
          saved['latitude'] == sent['latitude'] &&
          saved['longitude'] == sent['longitude'];
      return {...saved, ...sent, 'verification_status': same ? saved['verification_status'] : 'pending'};
    };

void main() {
  /// Opens the page from a button, so what it hands back on Save can be
  /// checked. [here] is where "Use My Current Location" finds the phone.
  Future<(FakeApi, List<FarmAddress?>)> open(
    WidgetTester tester,
    Map<String, FakeRoute> routes, {
    LatLng here = const LatLng(14.8620, 120.8100),
  }) async {
    final api = FakeApi(routes);
    final results = <FarmAddress?>[];
    // A tall screen, so the whole form is built and on screen.
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(
        // A Scaffold, like Account Settings, so the "saved" message shows.
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(await Navigator.of(context).push<FarmAddress>(
                MaterialPageRoute(
                  builder: (_) => FarmLocationPage(
                    userId: 7,
                    service: FarmService(client: api.client),
                    placeSearch: LocationSearchService(client: api.client),
                    locateDevice: () async => here,
                  ),
                ),
              )),
              child: const Text('Open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    });
    return (api, results);
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('with no farm yet, Save asks for the address and the pin and sends nothing', (tester) async {
    final (api, _) = await open(tester, {'GET /users/7/farm-address': (_) => null});

    expect(find.text('Add Your Farm'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));

    expect(find.text('Choose your region.'), findsOneWidget);
    expect(find.text('ZIP code is required.'), findsOneWidget);
    expect(find.text('Put the pin on your farm: move the map, or use your location.'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
  });

  testWidgets('a farm saved without a pin needs one before it can be saved', (tester) async {
    final (api, results) = await open(tester, {
      'GET /users/7/farm-address': (_) => _farm(status: 'rejected', pin: false),
      'PUT /users/7/farm-address': (_) => _farm(status: 'pending'),
    });

    expect(find.text('Not Verified'), findsOneWidget);
    // The address came back as saved, older town spelling matched to the list's.
    expect(find.text('BULIHAN'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));
    expect(find.text('Fix the field marked in red.'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);

    await tapAndSettle(tester, find.byKey(const Key('farm-location-use-my-location')));
    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));

    final sent = _sent(api);
    expect(sent['latitude'], 14.8620);
    expect(sent['longitude'], 120.8100);
    expect(sent['barangay'], 'BULIHAN');
    expect(sent['city_municipality'], 'MALOLOS CITY');
    expect(sent['zip_code'], '3000');
    expect(sent['street_details'], 'Purok 4');
    expect(sent['landmark'], isNull);
    // Back on the page it came from, with the farm as saved.
    expect(results.single?.status, FarmStatus.pending);
    expect(find.text('Farm saved. Kubo will check it before its pin shows on the map.'), findsOneWidget);
  });

  testWidgets('moving a verified farm asks first, since it goes back for checking', (tester) async {
    final (api, results) = await open(tester, {
      'GET /users/7/farm-address': (_) => _farm(),
      'PUT /users/7/farm-address': (_) => _farm(status: 'pending'),
    });

    expect(find.text('Verified Farm'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('farm-location-use-my-location')));
    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));

    expect(find.text('Move Your Farm?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);

    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));
    await tapAndSettle(tester, find.text('Move Farm'));
    expect(_sent(api)['latitude'], 14.8620);
    expect(results.single?.status, FarmStatus.pending);
  });

  testWidgets('saving a verified farm unchanged does not ask, and keeps it verified', (tester) async {
    // Saved with older spellings ("CITY OF MALOLOS", "Bulihan") that the
    // pickers show as the list's; sending those back would move the farm.
    final (api, results) = await open(tester, {
      'GET /users/7/farm-address': (_) => _farm(),
      'PUT /users/7/farm-address': _serverSave(_farm()),
    });

    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));

    expect(find.text('Move Your Farm?'), findsNothing);
    expect(_sent(api)['latitude'], 14.8613);
    expect(_sent(api)['city_municipality'], 'CITY OF MALOLOS');
    expect(_sent(api)['barangay'], 'Bulihan');
    expect(results.single?.status, FarmStatus.verified);
    expect(find.text('Farm saved.'), findsOneWidget);
  });

  testWidgets('a change made while saving stays on the page, unsaved', (tester) async {
    final answer = Completer<Object?>();
    final (api, results) = await open(tester, {
      'GET /users/7/farm-address': (_) => _farm(status: 'pending'),
      'PUT /users/7/farm-address': (_) => answer.future,
    });

    await tapAndSettle(tester, find.byKey(const Key('farm-location-use-my-location')));
    await tester.tap(find.byKey(const Key('farm-location-save')));
    await tester.pump();
    // Typed while the save is on its way.
    await tester.enterText(find.widgetWithText(TextField, 'Landmark (optional)'), 'Beside the chapel');
    await tester.pump();
    // Leaving now still asks.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard Changes?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Keep Editing'));

    await api.run(() async {
      answer.complete(_farm(status: 'pending'));
      await tester.pumpAndSettle();
    });
    expect(_sent(api)['landmark'], isNull);
    // Still open, with the landmark kept and still unsaved.
    expect(results, isEmpty);
    expect(find.text('Beside the chapel'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard Changes?'), findsOneWidget);
  });

  testWidgets('a phone outside the Philippines does not move the pin', (tester) async {
    final (api, _) = await open(
      tester,
      {
        'GET /users/7/farm-address': (_) => _farm(status: 'pending'),
        'PUT /users/7/farm-address': (_) => _farm(status: 'pending'),
      },
      here: const LatLng(35.68, 139.69),
    );

    await tapAndSettle(tester, find.byKey(const Key('farm-location-use-my-location')));
    expect(find.text('Your phone is outside the Philippines. Move the map to your farm instead.'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('farm-location-save')));
    expect(_sent(api)['latitude'], 14.8613);
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    await open(tester, {'GET /users/7/farm-address': (_) => _farm()});

    await tapAndSettle(tester, find.byKey(const Key('farm-location-use-my-location')));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard Changes?'), findsOneWidget);
  });

  test('FarmAddress sends empty optional fields as null', () {
    final farm = FarmAddress.fromJson(_farm());
    expect(farm.status, FarmStatus.verified);
    final json = FarmAddress(
      region: farm.region,
      province: farm.province,
      city: farm.city,
      barangay: farm.barangay,
      zipCode: farm.zipCode,
      streetDetails: '  ',
      latitude: farm.latitude,
      longitude: farm.longitude,
    ).toJson();
    expect(json['street_details'], isNull);
    expect(json['landmark'], isNull);
    expect(json['city_municipality'], 'CITY OF MALOLOS');
  });
}
