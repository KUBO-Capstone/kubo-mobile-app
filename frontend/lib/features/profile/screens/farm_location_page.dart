import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:philippines_rpcmb/philippines_rpcmb.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/farm_service.dart';
import '../../../shared/data/ph_addresses.dart';
import '../../../shared/widgets/kubo_discard_changes.dart';
import '../../../shared/widgets/kubo_map_controls.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import '../../../shared/widgets/kubo_picker_field.dart';
import '../../explore/services/location_search_service.dart';

/// Where the signed-in account's farm is: its address and its pin on the
/// map. Saving it makes a buyer a farmer. Kubo checks every new or moved
/// farm; until an admin verifies it the explore map shows the farmer's
/// listings at their town, and once verified at this pin, for everyone.
class FarmLocationPage extends StatefulWidget {
  const FarmLocationPage({
    super.key,
    required this.userId,
    this.service,
    this.placeSearch,
    this.locateDevice,
  });

  final int userId;

  /// Injected in tests; real clients otherwise.
  final FarmService? service;
  final LocationSearchService? placeSearch;

  /// Where the phone is. Injected in tests; GPS otherwise.
  final Future<LatLng> Function()? locateDevice;

  @override
  State<FarmLocationPage> createState() => _FarmLocationPageState();
}

/// Address fields that can be missing or wrong, for the messages under them.
enum _Field { region, province, city, barangay, zip }

/// Why the phone's position could not be used, in words for the farmer.
class _LocateFailure implements Exception {
  const _LocateFailure(this.message);

  final String message;
}

class _FarmLocationPageState extends State<FarmLocationPage> {
  late final FarmService _service = widget.service ?? FarmService();
  late final LocationSearchService _placeSearch = widget.placeSearch ?? LocationSearchService();
  final MapController _mapController = MapController();
  final TextEditingController _zip = TextEditingController();
  final TextEditingController _street = TextEditingController();
  final TextEditingController _landmark = TextEditingController();

  /// The farm as saved; null before one is added.
  FarmAddress? _farm;
  bool _loading = true;
  String? _loadError;
  bool _saving = false;

  String _region = '';
  String _province = '';
  String _city = '';
  String _barangay = '';

  /// Where the pin is: null until the farmer moves the map or uses their
  /// location (or a saved farm brings one).
  LatLng? _pin;

  bool _locating = false;
  String? _locateError;

  /// The page stops scrolling while a finger is on the map, so dragging the
  /// map moves the map and not the page.
  bool _touchingMap = false;

  /// Errors show under the fields once Save was tapped, then update as the
  /// farmer types.
  bool _showErrors = false;

  /// What the form held once loaded or saved; anything else is unsaved.
  String? _savedSnapshot;

  /// Counts town lookups, so only the latest one moves the map.
  int _townLookup = 0;

  @override
  void initState() {
    super.initState();
    for (final controller in [_zip, _street, _landmark]) {
      controller.addListener(_onEdited);
    }
    _load();
  }

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    if (widget.placeSearch == null) _placeSearch.dispose();
    _mapController.dispose();
    _zip.dispose();
    _street.dispose();
    _landmark.dispose();
    super.dispose();
  }

  void _onEdited() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final farm = await _service.fetch(widget.userId);
      if (!mounted) return;
      setState(() {
        _farm = farm;
        _fillFrom(farm);
        _loading = false;
        _savedSnapshot = _snapshot();
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _fillFrom(FarmAddress? farm) {
    _region = farm?.region ?? '';
    _province = farm?.province ?? '';
    _city = farm?.city ?? '';
    _barangay = farm?.barangay ?? '';
    _zip.text = farm?.zipCode ?? '';
    _street.text = farm?.streetDetails ?? '';
    _landmark.text = farm?.landmark ?? '';
    _pin = farm != null && farm.hasPin ? LatLng(farm.latitude!, farm.longitude!) : null;
    _matchAddressToPlaces();
  }

  // Older spellings ("Malolos") become the list's ("MALOLOS CITY"), so the
  // pickers show them as chosen. Names the list does not have are kept.
  void _matchAddressToPlaces() {
    final region = PhAddresses.findRegion(_region);
    if (region == null) return;
    _region = region.regionName;
    final ncr = PhAddresses.isNcr(region);
    final province = ncr ? null : PhAddresses.findByName(region.provinces, _province, (Province p) => p.name);
    if (!ncr && province == null) return;
    if (province != null) _province = province.name;
    final town = PhAddresses.findByName(PhAddresses.townsOf(region, province), _city, (Municipality t) => t.name);
    if (town == null) return;
    _city = town.name;
    _barangay = PhAddresses.findByName(town.barangays, _barangay, (String b) => b) ?? _barangay;
  }

  Region? get _regionEntry => PhAddresses.findRegion(_region);

  bool get _isNcr {
    final region = _regionEntry;
    return region != null && PhAddresses.isNcr(region);
  }

  Province? get _provinceEntry {
    final region = _regionEntry;
    if (region == null || PhAddresses.isNcr(region)) return null;
    return PhAddresses.findByName(region.provinces, _province, (Province p) => p.name);
  }

  List<Municipality> get _townOptions {
    final region = _regionEntry;
    return region == null ? const <Municipality>[] : PhAddresses.townsOf(region, _provinceEntry);
  }

  Municipality? get _townEntry => PhAddresses.findByName(_townOptions, _city, (Municipality t) => t.name);

  // Six decimals is about 10 cm: finer than that is not a real move.
  String _snapshot() => jsonEncode([
        _region,
        _province,
        _city,
        _barangay,
        _zip.text.trim(),
        _street.text.trim(),
        _landmark.text.trim(),
        _pin?.latitude.toStringAsFixed(6),
        _pin?.longitude.toStringAsFixed(6),
      ]);

  // Still guarded while a save is on its way: leaving then would lose the
  // answer (and any error). A successful save updates _savedSnapshot first.
  bool get _hasUnsavedChanges => _savedSnapshot != null && _savedSnapshot != _snapshot();

  Map<_Field, String> get _addressErrors {
    final zip = _zip.text.trim();
    return {
      if (_region.trim().isEmpty) _Field.region: tr('Choose your region.'),
      if (!_isNcr && _province.trim().isEmpty) _Field.province: tr('Choose your province.'),
      if (_city.trim().isEmpty) _Field.city: tr('Choose your city or municipality.'),
      if (_barangay.trim().isEmpty) _Field.barangay: tr('Choose your barangay.'),
      if (zip.isEmpty)
        _Field.zip: tr('ZIP code is required.')
      else if (!RegExp(r'^\d{4}$').hasMatch(zip))
        _Field.zip: tr('ZIP codes have 4 digits.'),
    };
  }

  String? _error(_Field field) => _showErrors ? _addressErrors[field] : null;

  // Once a town is chosen, the map goes there so the farmer only has to
  // nudge the pin onto the farm. Never once the pin is placed: that would
  // move the farm. A lookup that fails leaves the map where it is.
  Future<void> _showTown() async {
    if (_pin != null || _city.trim().isEmpty) return;
    final lookup = ++_townLookup;
    final area = _isNcr ? 'Metro Manila' : _province;
    try {
      final results = await _placeSearch.search('$_city, $area');
      if (!mounted || lookup != _townLookup || _pin != null || results.isEmpty) return;
      final place = LatLng(results.first.latitude, results.first.longitude);
      if (kuboPhilippineArea.contains(place)) _mapController.move(place, 14);
    } catch (error) {
      debugPrint('Town lookup failed: $error');
    }
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locateError = null;
    });
    try {
      final point = await (widget.locateDevice ?? _devicePosition)();
      if (!kuboPhilippineArea.contains(point)) {
        throw _LocateFailure(tr('Your phone is outside the Philippines. Move the map to your farm instead.'));
      }
      if (!mounted) return;
      _mapController.move(point, 17);
      setState(() => _pin = point);
    } on _LocateFailure catch (failure) {
      if (mounted) setState(() => _locateError = failure.message);
    } catch (error) {
      debugPrint('Farm location failed: $error');
      if (mounted) setState(() => _locateError = tr('Could not get your location. Move the map to your farm instead.'));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // The phone's position, asking for permission when it has not been given.
  // A fresh fix can take a while outdoors on a farm, so the last known one
  // stands in when it does not come.
  static Future<LatLng> _devicePosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw _LocateFailure(tr('Location services are turned off. Enable them in system settings, then try again.'));
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw _LocateFailure(tr('Kubo may not use your location. Allow it in system settings, or move the map to your farm instead.'));
    }
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
    } catch (error) {
      debugPrint('getCurrentPosition failed: $error');
      position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) {
      throw _LocateFailure(tr('No GPS signal yet. Try again outdoors, or move the map to your farm instead.'));
    }
    return LatLng(position.latitude, position.longitude);
  }

  Future<void> _save() async {
    final errors = _addressErrors;
    final pin = _pin;
    if (errors.isNotEmpty || pin == null) {
      setState(() => _showErrors = true);
      final count = errors.length + (pin == null ? 1 : 0);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(count == 1 ? tr('Fix the field marked in red.') : tr('Fix the {count} fields marked in red.', {'count': count})),
        ));
      return;
    }
    // A verified farm that moves goes back for checking: say so first.
    if (_farm?.status == FarmStatus.verified && _hasUnsavedChanges && !await _confirmMove()) return;
    if (!mounted) return;

    // What is sent, so edits made while it is on its way stay unsaved.
    final submitted = _snapshot();
    // Untouched, the farm goes back exactly as it was loaded: the pickers
    // respell older names ("Bulihan" as "BULIHAN"), which the server would
    // take as a moved farm and send a verified one back for checking.
    final loaded = _farm;
    final untouched = loaded != null && submitted == _savedSnapshot;
    setState(() => _saving = true);
    try {
      final farm = await _service.save(
        userId: widget.userId,
        farm: untouched
            ? FarmAddress(
                region: loaded.region,
                province: loaded.province,
                city: loaded.city,
                barangay: loaded.barangay,
                zipCode: loaded.zipCode,
                streetDetails: loaded.streetDetails,
                landmark: loaded.landmark,
                latitude: loaded.latitude,
                longitude: loaded.longitude,
              )
            : FarmAddress(
                region: _region.trim(),
                province: _isNcr ? '' : _province.trim(),
                city: _city.trim(),
                barangay: _barangay.trim(),
                zipCode: _zip.text.trim(),
                streetDetails: _street.text,
                landmark: _landmark.text,
                latitude: pin.latitude,
                longitude: pin.longitude,
              ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(farm.status == FarmStatus.pending
              ? tr('Farm saved. Kubo will check it before its pin shows on the map.')
              : tr('Farm saved.')),
        ));
      setState(() {
        _farm = farm;
        _saving = false;
        _savedSnapshot = submitted;
      });
      // Changed while saving: those changes stay on the page, unsaved.
      if (_snapshot() != submitted) return;
      // After the rebuild, so the unsaved-changes guard has let go.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(farm);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmMove() async {
    final move = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Move Your Farm?')),
        content: Text(tr('Your farm is verified. Changing it sends it back to Kubo for checking, and until then buyers see your listings at your town.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(tr('Move Farm'))),
        ],
      ),
    );
    return move == true;
  }

  @override
  Widget build(BuildContext context) {
    return KuboUnsavedChangesScope(
      hasUnsavedChanges: _hasUnsavedChanges,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: KuboPageAppBar(title: tr('Farm Location')),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.green))
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray)),
                          TextButton(onPressed: _load, child: Text(tr('Try Again'))),
                        ],
                      ),
                    ),
                  )
                : _form(),
        bottomNavigationBar: _loading || _loadError != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    key: const Key('farm-location-save'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
                        : Text(tr('Save'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _form() {
    final region = _regionEntry;
    final town = _townEntry;
    return ListView(
      physics: _touchingMap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _FarmStatusCard(farm: _farm),
        const SizedBox(height: 20),
        _Heading(tr('Farm Address')),
        const SizedBox(height: 4),
        KuboPickerField(
          label: tr('Region *'),
          value: _region,
          options: [for (final r in PhAddresses.regions) r.regionName],
          errorText: _error(_Field.region),
          onChanged: (value) => setState(() {
            _region = value;
            _province = '';
            _city = '';
            _barangay = '';
          }),
        ),
        if (!_isNcr) ...[
          const SizedBox(height: 14),
          KuboPickerField(
            label: tr('Province *'),
            value: _province,
            options: [for (final p in region?.provinces ?? const <Province>[]) p.name],
            disabledHint: tr('Choose a region first'),
            errorText: _error(_Field.province),
            onChanged: (value) => setState(() {
              _province = value;
              _city = '';
              _barangay = '';
            }),
          ),
        ],
        const SizedBox(height: 14),
        KuboPickerField(
          label: tr('City / Municipality *'),
          value: _city,
          options: [for (final t in _townOptions) t.name],
          disabledHint: _isNcr ? tr('Choose a region first') : tr('Choose a province first'),
          errorText: _error(_Field.city),
          onChanged: (value) {
            setState(() {
              _city = value;
              _barangay = '';
            });
            _showTown();
          },
        ),
        const SizedBox(height: 14),
        KuboPickerField(
          label: tr('Barangay *'),
          value: _barangay,
          options: town?.barangays ?? const <String>[],
          disabledHint: tr('Choose a city or municipality first'),
          errorText: _error(_Field.barangay),
          onChanged: (value) => setState(() => _barangay = value),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _zip,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: tr('ZIP Code *'), hintText: tr('4 digits'), errorText: _error(_Field.zip)),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _street,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(255)],
          decoration: InputDecoration(labelText: tr('Street Details (optional)')),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _landmark,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(255)],
          decoration: InputDecoration(labelText: tr('Landmark (optional)')),
        ),
        const SizedBox(height: 24),
        _Heading(tr('Pin on the Map')),
        const SizedBox(height: 4),
        Text(
          tr('Move the map until the pin sits on your farm.'),
          style: const TextStyle(color: AppColors.gray, fontSize: 12),
        ),
        const SizedBox(height: 10),
        _map(),
        if (_showErrors && _pin == null) ...[
          const SizedBox(height: 6),
          Text(
            tr('Put the pin on your farm: move the map, or use your location.'),
            style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('farm-location-use-my-location'),
          onPressed: _locating ? null : _useMyLocation,
          icon: _locating
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.green))
              : const Icon(Icons.my_location, color: AppColors.green),
          label: Text(tr('Use My Current Location'), style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700)),
        ),
        if (_locateError != null) ...[
          const SizedBox(height: 6),
          Text(_locateError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.softBackground, borderRadius: BorderRadius.circular(10)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.visibility_outlined, size: 16, color: AppColors.gray),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Once Kubo verifies your farm, everyone on Kubo can see this pin on the map. Until then they only see your town. Your street and landmark are only shown to buyers of your farm pickup orders.'),
                  style: const TextStyle(color: AppColors.gray, fontSize: 12, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _map() {
    final pin = _pin;
    return Listener(
      onPointerDown: (_) => setState(() => _touchingMap = true),
      onPointerUp: (_) => setState(() => _touchingMap = false),
      onPointerCancel: (_) => setState(() => _touchingMap = false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 280,
          child: Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: pin ?? kuboMapCountryCentre,
                    initialZoom: pin == null ? kuboMapCountryZoom : 16,
                    interactionOptions: kuboMapInteraction,
                    minZoom: kuboMapMinZoom,
                    maxZoom: kuboMapMaxZoom,
                    cameraConstraint: kuboMapBounds,
                    onMapEvent: kuboMapKeepInBounds(_mapController),
                    // The pin stays in the middle and the map moves under it:
                    // wherever the farmer leaves the map is where the farm is.
                    // Only their own moves place it; the town lookup and the
                    // zoom buttons do not.
                    onPositionChanged: (camera, hasGesture) {
                      if (!hasGesture) return;
                      if (_pin == null) {
                        setState(() => _pin = camera.center);
                      } else {
                        _pin = camera.center;
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      // Required by the OpenStreetMap tile usage policy.
                      userAgentPackageName: 'com.kubo.app',
                    ),
                    // Bottom left, as on the other maps: the zoom buttons own
                    // the right edge.
                    RichAttributionWidget(
                      alignment: AttributionAlignment.bottomLeft,
                      attributions: [TextSourceAttribution(tr('OpenStreetMap contributors'))],
                    ),
                  ],
                ),
              ),
              // The pin's point sits on the map's centre.
              IgnorePointer(
                child: Center(
                  child: Transform.translate(
                    offset: const Offset(0, -20),
                    child: Icon(
                      Icons.location_on,
                      size: 44,
                      color: pin == null ? AppColors.gray : AppColors.green,
                      shadows: const [Shadow(color: Color(0x55000000), blurRadius: 6)],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: KuboMapZoomControls(controller: _mapController),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the farm stands with Kubo's checks, and what buyers see meanwhile.
class _FarmStatusCard extends StatelessWidget {
  const _FarmStatusCard({required this.farm});

  final FarmAddress? farm;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, body) = switch (farm?.status) {
      null => (
          Icons.agriculture_outlined,
          AppColors.green,
          tr('Add Your Farm'),
          tr('Show buyers where your produce comes from. Kubo checks each farm before its pin shows on the map.'),
        ),
      FarmStatus.pending => (
          Icons.hourglass_top,
          const Color(0xFFB26A00),
          tr('Waiting for Kubo to Check'),
          tr('Until then, buyers see your listings at your town on the map.'),
        ),
      FarmStatus.verified => (
          Icons.verified_outlined,
          AppColors.green,
          tr('Verified Farm'),
          tr('Buyers see your listings at this pin on the map.'),
        ),
      FarmStatus.rejected => (
          Icons.error_outline,
          Colors.red.shade700,
          tr('Not Verified'),
          tr('Kubo could not verify this farm. Correct the address or pin, then save to send it for another check. Until then, buyers see your listings at your town.'),
        ),
    };
    return Container(
      key: const Key('farm-status-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: AppColors.gray, fontSize: 12, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w800));
  }
}
